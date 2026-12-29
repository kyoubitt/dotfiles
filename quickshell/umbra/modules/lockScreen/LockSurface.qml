pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Services.UPower
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.modules.bars
import qs.modules.bars.ilya as Ilya

// One lock surface per monitor, laid out and timed after ilyamiro's lock screen (serpantinum, src/quickshell/lock,
// AGPL-3.0): a big clock over the softened wallpaper. Any key or touch brings a column with you, the password and the
// reader, and it opens sideways into one wide panel: the weather and the computer on the left, messages and music on the
// right. A side with nothing to show stays closed. Unlocking closes the sides and folds the rest away.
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

    // 0..1 when the surface comes up: the clock fades and rises in, under or after the effect
    property real appear: 0
    NumberAnimation { id: appearAnim; target: root; property: "appear"; from: 0; to: 1; duration: BarStyle.ms(320); easing.type: Easing.OutCubic }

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
        interval: passwordInput.text === "" ? 15000 : 30000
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

    // The wallpaper goes soft as the lock comes up.
    LockBackdrop { id: wall; anchors.fill: parent; clear: 1 - root.appear }
    ShaderEffectSource { id: behind; anchors.fill: parent; sourceItem: wall; visible: false }
    Rectangle { anchors.fill: parent; color: "black"; opacity: 0.14 * Math.max(0, Math.min(1, root.centre)) }

    // a click does what a key does; beside the panel it closes it
    MouseArea { anchors.fill: parent; onClicked: { if (!root.loginView) root.showLogin(); else if (power.open) power.open = false; else if (passwordInput.text === "" && !root.lock.verifying) root.showClock() } }

    LockClock {
        id: clock
        x: Math.round((root.width - width) / 2)
        y: Math.round(root.height * 0.4 - height / 2 - 24 * (1 - root.appear))
        property real there: root.loginView ? 0 : 1
        Behavior on there { NumberAnimation { duration: BarStyle.ms(150); easing.type: Easing.OutCubic } }
        opacity: root.appear * there * (1 - root.unlockT); visible: opacity > 0
        scale: 0.92 + 0.08 * there
        backdrop: behind
    }

    // ---------------- the panel ----------------
    // Everything in it is laid out for a panel 1280 by 566 and made smaller together on a small screen (`k`).
    QtObject {
        id: panel
        readonly property bool reads: root.lock.fingerprint !== ""
        readonly property int core: 440
        readonly property int wing: 420
        readonly property bool room: root.width >= 1100
        readonly property bool hasLeft: left.any && room
        readonly property bool hasRight: (messages.any || song.shown) && room
        readonly property int full: core + (hasLeft ? wing : 0) + (hasRight ? wing : 0)
        readonly property int high: reads || hasLeft || hasRight ? 566 : 412
        readonly property real k: Math.min(1, (root.width - 48) / full, (root.height - 48) / high)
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
        readonly property real coreX: shell.x + leftW * open * k          // on the screen
    }
    Item {
        id: shell
        width: (panel.core + (panel.leftW + panel.rightW) * panel.open) * panel.k; height: panel.high * panel.k
        x: (root.width - width) / 2; y: Math.round((root.height - panel.high * panel.k) / 2 + panel.rise)
        opacity: Math.max(0, Math.min(1, root.centre)) * (1 - Math.max(0, (root.unlockT - 0.7) / 0.3)); visible: opacity > 0.01
        scale: (0.92 + 0.08 * root.centre) * Math.max(0, 1 - panel.fold)
        GlassPane { anchors.fill: parent; radius: BarStyle.radiusPane; backdrop: behind; frost: 7; color: Qt.alpha(BarStyle.surface, Math.max(0.6, Math.min(0.86, BarStyle.glassTint))); origin: Qt.point(shell.x, shell.y) }
        MouseArea { anchors.fill: parent }

        Item {
            anchors.fill: parent; clip: panel.open < 0.999
            Item {
                id: board
                width: panel.leftW + panel.core + panel.rightW; height: panel.high
                scale: panel.k; transformOrigin: Item.TopLeft
                x: -panel.leftW * (1 - panel.open) * panel.k

                LockSide { id: left; awake: root.wings > 0.5 && panel.hasLeft; visible: panel.leftW > 0 && panel.open > 0; opacity: Math.min(1, panel.open); x: panel.leftW - panel.wing + 20; y: 20; width: 392; height: parent.height - 40 }
                Item {
                    id: right
                    readonly property int gap: 12
                    visible: panel.rightW > 0 && panel.open > 0; opacity: Math.min(1, panel.open)
                    x: panel.leftW + panel.core + 8; y: 20; width: 392; height: parent.height - 40
                    Rectangle {
                        id: post; visible: messages.any; width: parent.width; height: song.shown ? Math.min(messages.implicitHeight + 36, parent.height - 108 - right.gap) : parent.height; radius: BarStyle.radiusLarge; color: BarStyle.card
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
                    // without a reader what is there spreads out, so nothing is left over at the bottom
                    readonly property int slack: panel.reads || panel.high < 500 ? 0 : 1
                    LockAvatar {
                        id: avatar
                        anchors.horizontalCenter: parent.horizontalCenter; y: 26 + middle.slack * 34
                        size: 190 + middle.slack * 30
                        state: root.authState
                    }
                    Row {
                        id: names
                        x: 30; y: 236 + middle.slack * 86; spacing: 10
                        Chip { icon: "person"; text: root.userName }
                        Chip {
                            readonly property bool bad: root.lock.failed
                            icon: root.lock.unlocking ? "lock_open" : bad ? "error" : root.capsLock ? "keyboard_capslock" : "lock"
                            text: root.lock.unlocking ? "Unlocked" : root.lock.verifying ? (root.slowCheck ? "Still checking" : "Checking") : bad ? (root.lock.failCount >= 3 ? "Wrong " + root.lock.failCount + " times" : "Wrong password") : root.capsLock ? "Caps Lock is on" : "Locked"
                            ink: bad ? BarStyle.danger : root.capsLock || root.lock.unlocking ? BarStyle.accent : BarStyle.text
                        }
                    }
        Item {
            id: fieldWrap
            x: 30; y: names.y + 54; width: 380; height: 46

            property real shakeOffset: 0
            property bool showPassword: false
            transform: Translate { x: fieldWrap.shakeOffset }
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

            Rectangle { anchors.fill: parent; radius: BarStyle.radiusMedium; opacity: fieldWrap.chrome; color: BarStyle.cardHigh }
            Rectangle {
                anchors.fill: parent
                radius: BarStyle.radiusMedium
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
                anchors.leftMargin: 14
                text: root.capsLock ? "keyboard_capslock" : root.lock.failed ? "error" : "key"
                fill: 1
                iconSize: 18
                color: root.lock.failed ? Appearance.colors.colError : root.fg
                opacity: (root.lock.failed || root.capsLock ? 1 : 0.65) * fieldWrap.chrome
            }

            TextInput {
                id: passwordInput
                anchors.fill: parent
                anchors.leftMargin: 76
                anchors.rightMargin: 76
                horizontalAlignment: TextInput.AlignHCenter
                cursorVisible: false
                cursorDelegate: Item {}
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
                    anchors.centerIn: parent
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
                // in the middle of the field, however long the password is
                width: Math.min(fieldWrap.width - 152, root.shownLength * 20 + 8)
                x: (fieldWrap.width - width) / 2; y: (fieldWrap.height - height) / 2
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
                anchors.rightMargin: 6
                width: 34
                height: 34
                radius: Math.max(0, BarStyle.radiusMedium - 4)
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


                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter; y: fieldWrap.y + 58 + middle.slack * 12; spacing: 8
                        Chip { slim: true; icon: "schedule"; text: DateTime.time }
                        Chip { slim: true; visible: glance.battery; icon: glance.plugged ? "battery_charging_full" : glance.level < 0.2 ? "battery_alert" : "battery_full"; text: Math.round(glance.level * 100) + "%"; ink: !glance.plugged && glance.level < 0.2 ? BarStyle.danger : BarStyle.text }
                        Chip { slim: true; visible: NiriService.keyboardLayoutNames.length > 1; icon: "keyboard"; text: String(NiriService.keyboardLayoutNames[NiriService.currentKeyboardLayoutIndex] ?? "").slice(0, 2).toUpperCase() }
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
        property bool slim: false
        width: slim ? words.width + 24 : 185; height: slim ? 32 : 44; radius: BarStyle.radiusMedium; color: BarStyle.card
        Row {
            id: words
            anchors.centerIn: parent; spacing: 8
            BarIcon { anchors.verticalCenter: parent.verticalCenter; name: chip.icon; size: chip.slim ? 16 : 19; fill: 1; color: chip.ink }
            BarText { anchors.verticalCenter: parent.verticalCenter; width: chip.slim ? implicitWidth : Math.min(implicitWidth, 135); elide: Text.ElideRight; textFormat: Text.PlainText; text: chip.text; color: chip.ink; font.pixelSize: BarStyle.px(chip.slim ? 13 : 14); font.weight: Font.DemiBold; font.features: { "tnum": 1 } }
        }
    }
    QtObject {
        id: glance
        readonly property var dev: UPower.displayDevice
        readonly property bool battery: dev.ready && dev.isLaptopBattery
        readonly property real level: battery ? dev.percentage : 0
        readonly property bool plugged: battery && [UPowerDeviceState.FullyCharged, UPowerDeviceState.Charging, UPowerDeviceState.PendingCharge].includes(dev.state)
    }

    // ---------------- the reader ----------------
    // Near the foot of the screen; it moves into the panel when that opens. Only there while the reader listens.
    Item {
        id: finger
        readonly property string st: root.lock.fingerprint
        property string last: "ready"
        onStChanged: if (st !== "") last = st
        readonly property real t: Math.max(0, Math.min(1, root.centre))
        readonly property real small: 150 * panel.k
        readonly property real restY: root.height * 0.86
        readonly property real homeY: shell.y + 476 * panel.k
        width: 190; height: 190
        scale: (1 + (small / 190 - 1) * t) * (root.loginView ? Math.max(0, 1 - panel.fold) : 1)
        x: root.width / 2 + (panel.coreX + panel.core * panel.k / 2 - root.width / 2) * t - width / 2
        y: Math.round(restY + (homeY - restY) * t - height / 2)
        opacity: (st === "" ? 0 : 1) * root.appear * (1 - Math.max(0, (root.unlockT - 0.6) / 0.4))
        Behavior on opacity { enabled: !root.lock.unlocking; NumberAnimation { duration: BarStyle.ms(200) } }
        FingerReader {
            anchors.fill: parent
            look: Config.options?.bars?.lock?.reader ?? "liquid"
            mood: finger.last; misses: root.lock.misses; allowed: root.lock.maxMisses
            ink: finger.t > 0.5 ? BarStyle.text : "#ffffff"
        }
        LockText {
            anchors { horizontalCenter: parent.horizontalCenter; top: parent.bottom; topMargin: -26 }
            text: finger.st === "off" ? "Use your password" : finger.st === "miss" ? "Not recognised" : ""
            font.pixelSize: Math.round(14 / finger.scale); font.weight: Font.Medium; color: finger.t > 0.5 ? BarStyle.text : "#ffffff"
        }
    }

    LockPower {
        id: power
        anchors { right: parent.right; bottom: parent.bottom; rightMargin: 28; bottomMargin: 28 }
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
