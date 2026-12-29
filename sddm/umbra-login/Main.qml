import QtQuick
import QtQuick.Effects
import QtQuick.Shapes

// Umbra's login screen. It opens on the very picture the boot screen ends with (plymouth/umbra); then the wallpaper
// sharpens, the eclipse rises behind the clock and the lock screen's panel opens under it.
// It stands alone (SDDM runs it as its own user): colours and picture come from theme.conf, which
// scripts/theme-sync.sh rewrites with every wallpaper.
Rectangle {
    id: root
    width: Screen.width; height: Screen.height
    color: conf("BackgroundColor", "#101010")

    readonly property real s: Math.max(0.6, height / 1080)
    readonly property color accent: conf("HighlightBackgroundColor", "#ffa620")
    readonly property color onAccent: conf("HighlightTextColor", "#101010")
    readonly property color glass: Qt.alpha(conf("FormBackgroundColor", "#101010"), 0.5)
    readonly property string face: "Google Sans Flex"

    property int session: Math.max(0, sessionModel.lastIndex)
    property int user: Math.max(0, userModel.lastIndex)
    property bool failed: false
    property bool checking: false
    // (count is read first, so these follow when SDDM fills its lists)
    readonly property var person: users.count > user ? users.itemAt(user) : null
    readonly property var desktop: sessions.count > session ? sessions.itemAt(session) : null
    readonly property bool askName: users.count === 0      // SDDM lists nobody: the name has to be typed
    readonly property string login: askName ? nameField.text : (person?.login || userModel.lastUser)

    function conf(key: string, other: string): string { const v = config[key]; return v ? String(v) : other }
    function enter(): void {
        if (checking || login === "") return
        failed = false; checking = true; patience.restart()
        sddm.login(login, password.text, session)
    }

    component Label: Text {
        color: "white"; font.family: root.face; font.pixelSize: Math.round(14 * root.s); renderType: Text.NativeRendering
        style: Text.Raised; styleColor: Qt.rgba(0, 0, 0, 0.4)
    }
    component Icon: Text {
        font.family: "Material Symbols Rounded"; font.pixelSize: Math.round(22 * root.s); color: "white"; renderType: Text.NativeRendering
    }

    // what SDDM knows, readable by index
    Repeater { id: users; model: userModel; Item { required property var model; readonly property string login: model.name ?? ""; readonly property string shown: model.realName || model.name || ""; readonly property string icon: model.icon ?? "" } }
    Repeater { id: sessions; model: sessionModel; Item { required property var model; readonly property string shown: model.name ?? "" } }

    Connections {
        target: sddm
        function onLoginFailed(): void { root.checking = false; root.failed = true; password.text = ""; password.forceActiveFocus(); shake.restart() }
        function onLoginSucceeded(): void { root.checking = false; leave.start() }
    }
    // never stay stuck on "checking" when no answer comes
    Timer { id: patience; interval: 15000; onTriggered: root.checking = false }
    NumberAnimation { id: leave; target: root; property: "leaving"; to: 1; duration: 260; easing.type: Easing.InCubic }
    property real leaving: 0
    // 0..1 each, one after the other
    property real light: 0
    property real open: 0
    SequentialAnimation {
        running: true
        PauseAnimation { duration: 350 }                 // the first frames of a cold start are slow
        NumberAnimation { target: root; property: "light"; to: 1; duration: 900; easing.type: Easing.InOutCubic }
        NumberAnimation { target: root; property: "open"; to: 1; duration: 320; easing.type: Easing.OutBack; easing.overshoot: 1.1 }
    }

    // ---------- the picture
    Item {
        id: picture
        anchors.fill: parent
        Image { id: paper; anchors.fill: parent; source: "file://" + root.conf("Background", ""); fillMode: Image.PreserveAspectCrop; asynchronous: false; sourceSize.height: root.height; visible: root.light >= 1 }
        MultiEffect { anchors.fill: parent; visible: root.light < 1; source: paper; autoPaddingEnabled: false; blurEnabled: true; blurMax: 64; blur: 1 - root.light }
        Rectangle { anchors.fill: parent; color: "black"; opacity: 0.22 + 0.38 * (1 - root.light) }
    }
    ShaderEffectSource { id: behind; anchors.fill: parent; sourceItem: picture; visible: false; smooth: true }
    MouseArea { anchors.fill: parent; onClicked: (root.askName ? nameField : password).forceActiveFocus() }

    // ---------- what the boot screen left on the screen. It may still be of an older wallpaper: this one shines through as it
    // sharpens, so the change is never seen. Without the boot screen the wallpaper starts out dark and soft by itself.
    component Shot: Image {
        property string name
        source: name !== "ring" && !eclipse.booted ? "" : "file://" + root.conf("BootPictures", "/usr/share/plymouth/themes/umbra") + "/" + name + ".png"; asynchronous: false; smooth: true
    }
    Shot { id: back; name: "back"; anchors.fill: parent; fillMode: Image.PreserveAspectCrop; opacity: 1 - Math.min(1, root.light * 1.5); visible: opacity > 0 }
    Item {
        id: eclipse
        readonly property bool booted: ring.status === Image.Ready
        readonly property real u: Math.min(1.5, root.height / 1080)
        readonly property real small: clock.height * 0.42 / (216 * u)      // round the clock in the end
        width: 1; height: 1
        x: Math.round(root.width / 2); y: Math.round(root.height / 2 + (clock.y + clock.height * 0.56 - root.height / 2) * root.light)
        scale: 1 + (small - 1) * root.light
        opacity: 1 - root.leaving
        Item {
            scale: eclipse.u; opacity: 1 - Math.max(0, Math.min(1, root.light * 1.6 - 0.4)); visible: eclipse.booted && opacity > 0
            Repeater { model: 3; Shot { required property int index; name: "corona-" + index; anchors.centerIn: parent; opacity: 0.5 + 0.5 * Math.cos(1.1 - index * 2 * Math.PI / 3) } }
            Shot { name: "moon"; anchors.centerIn: parent }
            Shot { id: ring; name: "ring"; anchors.centerIn: parent }
            Shot { name: "star"; x: 216 * Math.SQRT1_2 - width / 2; y: -216 * Math.SQRT1_2 - height / 2 }
        }
        Eclipse { width: 540 * eclipse.u; anchors.centerIn: parent; light: root.accent; dark: "#000000"; moon: 1 - 0.5 * root.light; opacity: eclipse.booted ? 0.75 * Math.max(0, root.light * 1.6 - 0.6) : 1 - 0.25 * root.light }
    }

    Item {
        id: front
        anchors.fill: parent
        opacity: Math.max(0, (root.light - 0.4) / 0.6) * (1 - root.leaving)

        // ---------- date and clock
        Label {
            id: date
            x: Math.round((parent.width - width) / 2); y: Math.round(118 * root.s)
            font.pixelSize: Math.round(20 * root.s); font.weight: Font.DemiBold
        }
        GlassText {
            id: clock
            x: Math.round((parent.width - width) / 2); y: Math.round(126 * root.s)
            font.family: root.face; font.pixelSize: Math.round(210 * root.s); font.weight: Font.DemiBold; font.letterSpacing: -10 * root.s
            font.variableAxes: ({ "ROND": 100 })
            backdrop: behind
        }
        Timer {
            interval: 1000; running: true; repeat: true; triggeredOnStart: true
            onTriggered: { const now = new Date(); clock.text = Qt.formatTime(now, "hh:mm"); date.text = Qt.locale().toString(now, "dddd d MMMM") }
        }

        // ---------- the panel, as on the lock screen
        GlassPane {
            id: panel
            width: Math.round(440 * root.s); height: Math.round((root.askName ? 398 : 334) * root.s)
            x: Math.round((parent.width - width) / 2); y: Math.round(clock.y + clock.height + 36 * root.s + 40 * (1 - root.open))
            radius: 32 * root.s; color: Qt.alpha(root.conf("FormBackgroundColor", "#101010"), 0.62); backdrop: behind; frost: 7
            opacity: Math.max(0, Math.min(1, root.open)); scale: 0.92 + 0.08 * root.open
        }
        // everything on it moves with it
        Item { id: content; anchors.fill: parent; opacity: panel.opacity; transform: Translate { y: 40 * (1 - root.open) } }

        // ---------- who
        Item {
            id: who
            width: Math.round(104 * root.s); height: width
            parent: content
            x: Math.round((parent.width - width) / 2); y: Math.round(clock.y + clock.height + 60 * root.s)
            readonly property string picture: root.person?.icon ?? ""
            Rectangle { anchors.fill: parent; radius: width / 2; color: Qt.rgba(1, 1, 1, 0.1); border.width: 2; border.color: Qt.alpha(root.accent, 0.9) }
            Label {
                anchors.centerIn: parent
                text: (root.login || "?").charAt(0).toUpperCase(); color: root.accent
                font.pixelSize: Math.round(42 * root.s); font.weight: Font.DemiBold; visible: photo.status !== Image.Ready || !photo.own
            }
            Image {
                id: photo
                // SDDM's own grey stand-in is not a picture of anyone
                readonly property bool own: who.picture !== "" && !who.picture.includes("/.face.icon") && !who.picture.includes("/faces/")
                anchors.fill: parent; source: own ? who.picture : ""; fillMode: Image.PreserveAspectCrop; visible: false; sourceSize: Qt.size(256, 256)
            }
            Canvas {
                id: round
                anchors.fill: parent; anchors.margins: 5; visible: photo.own && photo.status === Image.Ready
                Connections { target: photo; function onStatusChanged(): void { if (photo.status === Image.Ready) round.loadImage(photo.source) } }
                onImageLoaded: requestPaint()
                onPaint: { if (!photo.own) return; const c = getContext("2d"); c.reset(); c.beginPath(); c.arc(width / 2, height / 2, width / 2, 0, 2 * Math.PI); c.clip(); c.drawImage(photo.source, 0, 0, width, height) }
            }
            MouseArea { anchors.fill: parent; enabled: users.count > 1; cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor; onClicked: { root.user = (root.user + 1) % users.count; password.text = ""; root.failed = false } }
        }
        Label {
            id: name
            parent: content
            visible: !root.askName
            x: Math.round((parent.width - width) / 2); y: who.y + who.height + Math.round(12 * root.s)
            text: root.person?.shown || userModel.lastUser
            font.pixelSize: Math.round(22 * root.s); font.weight: Font.Bold
        }

        // ---------- name (only when SDDM lists nobody) and password
        component Field: Item {
            id: field
            property alias input: entry
            property alias text: entry.text
            property string hint: ""
            property bool secret: false
            property color edge: "transparent"
            signal accepted()
            width: Math.round(372 * root.s); height: Math.round(54 * root.s)
            function forceActiveFocus(): void { entry.forceActiveFocus() }
            Rectangle { anchors.fill: parent; radius: height / 2; color: Qt.rgba(1, 1, 1, 0.12) }
            Rectangle { anchors.fill: parent; radius: height / 2; color: "transparent"; border.width: 2; border.color: field.edge; Behavior on border.color { ColorAnimation { duration: 180 } } }
            TextInput {
                id: entry
                anchors.fill: parent; anchors.leftMargin: 24 * root.s; anchors.rightMargin: 56 * root.s
                verticalAlignment: TextInput.AlignVCenter; clip: true
                echoMode: field.secret ? TextInput.Password : TextInput.Normal; passwordCharacter: "●"
                color: "white"; selectionColor: root.accent; selectedTextColor: root.onAccent
                font.family: root.face; font.pixelSize: Math.round((field.secret ? 13 : 16) * root.s); font.letterSpacing: field.secret ? 4 : 0
                onAccepted: field.accepted()
                onTextEdited: root.failed = false
            }
            Label { anchors.verticalCenter: parent.verticalCenter; x: 24 * root.s; text: field.hint; visible: entry.text === ""; opacity: 0.7; font.pixelSize: Math.round(16 * root.s) }
        }
        Field {
            id: nameField
            parent: content
            visible: root.askName
            x: Math.round((parent.width - width) / 2); y: password.y - height - Math.round(10 * root.s)
            hint: "Name"; onAccepted: password.forceActiveFocus()
        }
        Field {
            id: password
            parent: content
            property real push: 0
            x: Math.round((parent.width - width) / 2 + push); y: Math.round(name.y + 52 * root.s + (root.askName ? 40 * root.s : 0))
            hint: "Password"; secret: true
            edge: root.failed ? "#ff8a80" : (input.activeFocus ? Qt.alpha(root.accent, 0.9) : "transparent")
            onAccepted: root.enter()
            input.enabled: !root.checking
            Rectangle {
                anchors.right: parent.right; anchors.rightMargin: 9 * root.s; anchors.verticalCenter: parent.verticalCenter
                width: Math.round(36 * root.s); height: width; radius: width / 2; color: root.accent
                opacity: password.text !== "" && !root.checking ? 1 : 0.5
                Behavior on opacity { NumberAnimation { duration: 150 } }
                Icon { anchors.centerIn: parent; text: "arrow_forward"; color: root.onAccent; font.pixelSize: Math.round(20 * root.s) }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.enter() }
            }
            SequentialAnimation {
                id: shake
                NumberAnimation { target: password; property: "push"; to: -14; duration: 60 }
                NumberAnimation { target: password; property: "push"; to: 11; duration: 80 }
                NumberAnimation { target: password; property: "push"; to: -6; duration: 80 }
                NumberAnimation { target: password; property: "push"; to: 0; duration: 90 }
            }
        }
        Label {
            parent: content
            x: Math.round((parent.width - width) / 2); y: password.y + password.height + Math.round(12 * root.s)
            color: root.failed && !root.checking ? "#ff8a80" : "white"
            text: root.checking ? "Checking…" : root.failed ? "Wrong password, try again" : keyboard.capsLock ? "Caps Lock is on" : ""
            font.weight: Font.Medium
        }

        // ---------- session and power: the power menu's bar, small
        component Round: Item {
            id: pill
            property string icon
            property string label
            property bool hold: false           // power buttons want a short hold, like the power menu
            property color tone: root.accent
            property real held: 0
            readonly property bool lit: ma.containsMouse || ma.pressed || brief.running
            readonly property string says: brief.running ? "Keep holding" : label
            signal used()
            width: Math.round(48 * root.s); height: width
            scale: lit ? 1.16 : 1; Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
            Rectangle { anchors.fill: parent; radius: width / 2; color: Qt.alpha(pill.hold && pill.held > 0 ? pill.tone : "white", pill.lit ? 0.22 : 0); Behavior on color { ColorAnimation { duration: 120 } } }
            Icon { anchors.centerIn: parent; text: pill.icon; font.pixelSize: Math.round(24 * root.s); color: pill.tone === root.accent ? "white" : pill.tone }
            Shape {                             // closes while it is held
                anchors.fill: parent; visible: pill.held > 0; preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    fillColor: "transparent"; strokeColor: pill.tone; strokeWidth: 3 * root.s; capStyle: ShapePath.RoundCap
                    PathAngleArc { centerX: pill.width / 2; centerY: centerX; radiusX: pill.width / 2 - 1.5 * root.s; radiusY: radiusX; startAngle: -90; sweepAngle: 360 * pill.held }
                }
            }
            Timer { id: brief; interval: 1100 }
            MouseArea {
                id: ma
                anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                onClicked: if (!pill.hold) pill.used()
                onPressed: if (pill.hold) { brief.stop(); drain.stop(); fill.start() }
                onReleased: if (pill.hold) { if (pill.held < 1) brief.restart(); fill.stop(); drain.start() }
                onCanceled: { fill.stop(); drain.start() }
            }
            NumberAnimation { id: fill; target: pill; property: "held"; to: 1; duration: 700; onFinished: if (pill.held >= 1) pill.used() }
            NumberAnimation { id: drain; target: pill; property: "held"; to: 0; duration: 200 }
        }
        GlassPane {
            id: bar
            visible: buttons.width > 0
            width: buttons.width + Math.round(24 * root.s); height: Math.round(68 * root.s); radius: height / 2
            x: Math.round((parent.width - width) / 2); y: Math.round(parent.height - height - 78 * root.s + 30 * (1 - root.open))
            color: panel.color; backdrop: behind; frost: 7; opacity: panel.opacity
        }
        Row {
            id: buttons
            x: Math.round((parent.width - width) / 2); y: Math.round(bar.y + (bar.height - height) / 2); spacing: Math.round(10 * root.s); opacity: panel.opacity
            Round { icon: "desktop_windows"; label: root.desktop?.shown || "Session"; visible: sessions.count > 1; onUsed: root.session = (root.session + 1) % sessions.count }
            Round { icon: "bedtime"; label: "Sleep"; visible: sddm.canSuspend; hold: true; onUsed: sddm.suspend() }
            Round { icon: "restart_alt"; label: "Restart"; visible: sddm.canReboot; hold: true; onUsed: sddm.reboot() }
            Round { icon: "power_settings_new"; label: "Shut down"; tone: "#ff8a80"; visible: sddm.canPowerOff; hold: true; onUsed: sddm.powerOff() }
        }
        Label {
            readonly property Item on: { for (let i = 0; i < buttons.children.length; i++) if (buttons.children[i].lit) return buttons.children[i]; return null }
            x: Math.round((parent.width - width) / 2); y: bar.y + bar.height + Math.round(16 * root.s)
            text: on?.says ?? ""; font.pixelSize: Math.round(15 * root.s); font.weight: Font.Medium; opacity: on ? 1 : 0; Behavior on opacity { NumberAnimation { duration: 120 } }
        }
    }
    Component.onCompleted: (askName ? nameField : password).forceActiveFocus()
}
