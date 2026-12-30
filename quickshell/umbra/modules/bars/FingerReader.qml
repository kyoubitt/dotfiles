import QtQuick
import QtQuick.Shapes

// The fingerprint reader, on the lock screen and in Settings: serpantinum's six looks with its sizes and times
// (FingerprintIndicator by ilyamiro). A quiet print that breathes while it waits and fills on the right finger, a shake and
// a red flash on a wrong one. Below it, if there is a `label`, that and a dot for each try.
Item {
    id: root
    property string look: "classic"         // classic, ring, scanner, pulse, orbit, liquid
    property string mood: "ready"           // ready, touch, miss, ok, off
    property real level: 0                  // 0..1, how much of a finger is saved (Settings)
    property int misses: 0
    property int allowed: 5
    property string label: ""
    property string family: BarStyle.displayFont
    property int textSize: 12
    property bool moving: visible && BarStyle.motion !== "off"
    property color ink: BarStyle.subtext    // the print at rest, in the looks that fill it
    width: 73; height: width

    readonly property real mark: width / 1.7
    readonly property bool shader: look === "orbit" || look === "liquid"
    readonly property bool tinted: look === "ring" || look === "pulse" || shader
    readonly property bool halted: mood === "off"
    readonly property bool lively: mood === "ready" || mood === "touch"
    readonly property bool quick: mood === "touch"
    property color tone: mood === "miss" || mood === "off" ? BarStyle.danger : mood === "ok" ? BarStyle.success : BarStyle.accent
    Behavior on tone { ColorAnimation { duration: 250 } }
    property real fill: mood === "ok" ? 1 : level
    Behavior on fill { NumberAnimation { duration: root.mood === "ok" ? 300 : 360; easing.type: Easing.OutCubic } }

    property real breath: 0.9
    SequentialAnimation {
        running: root.moving && root.mood === "ready"; loops: Animation.Infinite
        NumberAnimation { target: root; property: "breath"; to: 0.72; duration: 1100; easing.type: Easing.InOutSine }
        NumberAnimation { target: root; property: "breath"; to: 0.9; duration: 1100; easing.type: Easing.InOutSine }
    }

    function shake(): void { shaking.restart(); flashing.restart(); burst.restart() }
    onMoodChanged: { if (mood === "miss") shake(); else if (mood === "ok") { popping.restart(); locking.restart(); sparks.restart() } }
    property real nudge: 0                  // in widths of the print
    SequentialAnimation {
        id: shaking
        NumberAnimation { target: root; property: "nudge"; to: -0.14; duration: 55; easing.type: Easing.OutQuad }
        NumberAnimation { target: root; property: "nudge"; to: 0.12; duration: 90; easing.type: Easing.InOutQuad }
        NumberAnimation { target: root; property: "nudge"; to: -0.08; duration: 80; easing.type: Easing.InOutQuad }
        NumberAnimation { target: root; property: "nudge"; to: 0.04; duration: 70; easing.type: Easing.InOutQuad }
        NumberAnimation { target: root; property: "nudge"; to: 0; duration: 60; easing.type: Easing.InQuad }
    }
    property real wobble: 0
    NumberAnimation { id: burst; target: root; property: "wobble"; from: 0; to: 1; duration: 760; easing.type: Easing.OutCubic }

    component Disc: Rectangle { anchors.centerIn: parent; width: root.mark * 1.28; height: width; radius: width / 2; color: root.tone }

    // ---- classic: a soft disc, and one like it that grows and fades
    Disc { visible: root.look === "classic"; opacity: root.halted ? 0.04 : 0.07 }
    Disc {
        id: ripple
        visible: root.look === "classic"; opacity: 0
        SequentialAnimation {
            running: root.moving && root.lively && root.look === "classic"; loops: Animation.Infinite
            onRunningChanged: if (!running) ripple.opacity = 0
            ParallelAnimation {
                NumberAnimation { target: ripple; property: "scale"; from: 1; to: 1.3; duration: root.quick ? 1100 : 2400; easing.type: Easing.OutCubic }
                NumberAnimation { target: ripple; property: "opacity"; from: 0.1; to: 0; duration: root.quick ? 1100 : 2400; easing.type: Easing.OutQuad }
            }
            PauseAnimation { duration: root.quick ? 200 : 700 }
        }
    }
    Disc {
        id: flash
        color: BarStyle.danger; opacity: 0; visible: root.look !== "scanner"
        SequentialAnimation {
            id: flashing
            NumberAnimation { target: flash; property: "opacity"; to: 0.3; duration: 90; easing.type: Easing.OutQuad }
            NumberAnimation { target: flash; property: "opacity"; to: 0; duration: 520; easing.type: Easing.OutCubic }
        }
    }

    // ---- ring: closes as far as it is filled; a quarter runs round it while it waits
    component Arc: Shape {
        id: arc
        property real sweep: 360
        property real strong: 1
        anchors.centerIn: parent; width: root.mark * 1.5; height: width; visible: root.look === "ring"; preferredRendererType: Shape.CurveRenderer
        ShapePath {
            fillColor: "transparent"; strokeColor: Qt.alpha(root.tone, arc.strong); strokeWidth: root.mark * 0.07; capStyle: ShapePath.RoundCap
            PathAngleArc { centerX: arc.width / 2; centerY: centerX; radiusX: (arc.width - root.mark * 0.07) / 2; radiusY: radiusX; startAngle: -90; sweepAngle: arc.sweep }
        }
    }
    Arc { strong: 0.2 }
    Arc { sweep: 360 * Math.min(1, root.fill); opacity: root.fill > 0.005 ? 1 : 0 }
    Arc {
        sweep: 90; opacity: root.lively && root.fill < 0.05 ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 250 } }
        RotationAnimation on rotation { running: root.moving && root.look === "ring" && root.lively; loops: Animation.Infinite; from: 0; to: 360; duration: root.quick ? 900 : 2600 }
    }

    // ---- pulse: three rings, one after the other
    Repeater {
        model: root.look === "pulse" ? 3 : 0
        Rectangle {
            id: wave
            required property int index
            readonly property int apart: root.quick ? 260 : 700
            anchors.centerIn: parent; width: root.mark * 1.1; height: width; radius: width / 2; color: "transparent"; opacity: 0
            border.width: Math.max(1, root.mark * 0.035); border.color: root.tone
            SequentialAnimation {
                running: root.moving && root.lively; loops: Animation.Infinite
                onRunningChanged: if (!running) wave.opacity = 0
                PauseAnimation { duration: wave.index * wave.apart }
                ParallelAnimation {
                    NumberAnimation { target: wave; property: "scale"; from: 1; to: 1.5; duration: root.quick ? 800 : 2100; easing.type: Easing.OutCubic }
                    NumberAnimation { target: wave; property: "opacity"; from: 0.55; to: 0; duration: root.quick ? 800 : 2100; easing.type: Easing.OutQuad }
                }
                PauseAnimation { duration: (2 - wave.index) * wave.apart }
            }
        }
    }

    // ---- orbit and liquid
    property real clock: 0
    NumberAnimation on clock { running: root.moving && root.shader; loops: Animation.Infinite; from: 0; to: 3600; duration: 3600000 }
    property real spin: lively ? 1 : 0
    Behavior on spin { NumberAnimation { duration: 250 } }
    ShaderEffect {
        anchors.fill: parent; visible: root.shader
        readonly property bool wet: root.look === "liquid"
        property vector2d itemSize: Qt.vector2d(width, height)
        property color accentColor: root.tone
        property vector4d params: Qt.vector4d(root.clock, root.fill, root.wobble, wet ? 1 : 0)
        property vector4d cfg: Qt.vector4d(root.spin, root.quick ? (wet ? 2 : 5) : (wet ? 1 : 2.4), 0, 0)
        fragmentShader: Qt.resolvedUrl("../lockScreen/shaders/reader.frag.qsb")
    }

    // ---- scanner: four corners and a line going up and down
    Item {
        id: frame
        visible: root.look === "scanner"
        anchors.centerIn: parent; anchors.horizontalCenterOffset: root.nudge * root.mark; width: root.mark * 1.45; height: width
        SequentialAnimation {
            id: locking
            NumberAnimation { target: frame; property: "scale"; to: 1.18; duration: 120; easing.type: Easing.OutQuad }
            NumberAnimation { target: frame; property: "scale"; to: 1; duration: 250; easing.type: Easing.OutBack; easing.overshoot: 2 }
        }
        Repeater {
            model: 4
            Shape {
                id: corner
                required property int index
                readonly property real o: root.mark * 0.03
                readonly property real a: width * 0.24
                anchors.fill: parent; rotation: index * 90; preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    fillColor: "transparent"; strokeColor: root.tone; strokeWidth: root.mark * 0.06; capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin
                    startX: corner.o; startY: corner.o + corner.a
                    PathLine { x: corner.o; y: corner.o }
                    PathLine { x: corner.o + corner.a; y: corner.o }
                }
            }
        }
        Rectangle {
            property real at: 0
            SequentialAnimation on at {
                running: root.moving && root.look === "scanner" && root.lively; loops: Animation.Infinite
                NumberAnimation { to: 1; duration: root.quick ? 500 : 1300; easing.type: Easing.InOutSine }
                NumberAnimation { to: 0; duration: root.quick ? 500 : 1300; easing.type: Easing.InOutSine }
            }
            x: (parent.width - width) / 2; y: parent.height * 0.12 + at * (parent.height * 0.76 - height)
            width: parent.width * 0.78; height: Math.max(2, root.mark * 0.045); radius: height / 2; color: root.tone
            opacity: root.lively ? 0.9 : 0
            Behavior on opacity { NumberAnimation { duration: 250 } }
        }
    }

    // ---- the print
    Item {
        id: glyph
        anchors.centerIn: parent; anchors.horizontalCenterOffset: root.nudge * root.mark; width: root.mark; height: width
        SequentialAnimation {
            id: popping
            NumberAnimation { target: glyph; property: "scale"; to: 1.14; duration: 170; easing.type: Easing.OutCubic }
            NumberAnimation { target: glyph; property: "scale"; to: 1; duration: 250; easing.type: Easing.OutBack; easing.overshoot: 1.6 }
        }
        BarIcon { anchors.centerIn: parent; name: "fingerprint"; size: Math.round(root.mark * 0.94); color: root.tinted ? root.tone : root.ink; opacity: root.halted ? 0.45 : root.mood === "ready" ? root.breath : 0.85 }
        Item {
            id: risen
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: root.tinted ? 0 : parent.height * root.fill; clip: true; visible: height > 0
            BarIcon { x: (glyph.width - width) / 2; y: (glyph.height - height) / 2 - risen.y; name: "fingerprint"; size: Math.round(root.mark * 0.94); color: root.tone }
        }
    }

    ShaderEffect {
        anchors.centerIn: parent; width: root.width * 2; height: width; visible: t > 0 && t < 1
        property real t: 0
        property vector2d itemSize: Qt.vector2d(width, height)
        property color accentColor: BarStyle.success
        property vector4d params: Qt.vector4d(t, 2, 0, 0)
        fragmentShader: Qt.resolvedUrl("shaders/burst.frag.qsb")
        NumberAnimation on t { id: sparks; running: false; from: 0; to: 1; duration: 500 }
    }

    // ---- what it says
    onLabelChanged: { words.text = label; if (label !== "") swap.restart() }
    NumberAnimation { id: swap; target: words; property: "opacity"; from: 0; to: 1; duration: 250; easing.type: Easing.OutCubic }
    BarText {
        id: words; font.family: root.family
        visible: root.label !== ""
        anchors { top: parent.bottom; topMargin: root.mark * 0.04; horizontalCenter: parent.horizontalCenter }
        font.pixelSize: root.textSize; font.hintingPreference: Font.PreferDefaultHinting; font.weight: Font.Medium; color: root.mood === "ready" ? BarStyle.subtext : root.tone
    }
    Row {
        visible: root.label !== ""; opacity: root.misses > 0 && root.mood !== "ok" ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 250 } }
        anchors { top: words.bottom; topMargin: root.mark * 0.1; horizontalCenter: parent.horizontalCenter } spacing: root.mark * 0.08
        Repeater {
            model: root.allowed
            Rectangle {
                required property int index
                readonly property bool gone: index < root.misses
                width: root.mark * 0.1; height: width; radius: width / 2; color: gone ? BarStyle.danger : BarStyle.subtext; opacity: gone ? 1 : 0.45; scale: gone ? 1 : 0.8
                Behavior on color { ColorAnimation { duration: 250 } }
                Behavior on scale { NumberAnimation { duration: 250; easing.type: Easing.OutBack; easing.overshoot: 2 } }
            }
        }
    }
}
