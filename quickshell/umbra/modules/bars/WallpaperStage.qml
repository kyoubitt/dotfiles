pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects

// Draws the wallpaper and, when `source` changes, reveals the new picture over the old one with a
// transition: fade, a wipe from any side, an opening from the middle, a circle growing from a point,
// blinds, or a zoom, all of clipped copies and masks; or one of the ten in shaders/wallpaper.frag. The kind and where it
// starts come from WallpaperState.changeTo. A video wallpaper plays over its still picture once that has arrived.
Item {
    id: root

    property url source
    property url from: ""                  // what is on screen
    property url to: ""                    // what is being revealed
    property string kind: "fade"
    property real ox: 0.5
    property real oy: 0.5
    property real p: 0                     // progress, 0 to 1
    property bool running: false
    property bool finishing: false
    readonly property int blindCount: 12
    readonly property int fancy: WallpaperState.fancy.findIndex(k => k.v === root.kind) + 1       // the shader's number, 0 for none
    property real seed: 0
    property var next: null                // how the next picture comes in, instead of asking WallpaperState
    property string video: ""
    property bool paused: false

    onSourceChanged: {
        if (root.from.toString() === "") { root.from = root.source; return }
        if (root.source === root.from && !root.running) return
        if (root.running) {
            // Interrupted: land on what was coming, then carry on with a quick fade.
            anim.stop()
            root.from = root.to
            root.running = false
            root.p = 0
            root.pending = { kind: "fade", quick: true }
        } else {
            root.pending = root.next ?? WallpaperState.changeTo(String(root.source))
        }
        root.next = null
        root.to = root.source
        root.arm = true
        root.tryStart()
    }
    property var pending: null
    property bool arm: false

    function tryStart(): void {
        if (!root.arm || probe.status !== Image.Ready) return
        root.arm = false
        root.kind = root.pending.kind
        root.ox = root.pending.x ?? 0.5
        root.oy = root.pending.y ?? 0.5
        root.seed = root.pending.seed ?? 0
        anim.easing.type = root.fancy ? Easing.InOutQuad : Easing.InOutCubic
        anim.duration = root.pending.quick || BarStyle.pace === 0 ? 350 : (root.kind === "fade" ? 700 : root.fancy ? 1250 : root.kind === "circle" || root.kind === "blinds" ? 1000 : 900) * WallpaperState.slow
        root.p = 0
        root.running = true
        anim.restart()
    }
    function finish(): void {
        root.from = root.to
        root.finishing = true
        settle.restart()
    }

    // Kept ready for `probe`, which asks for the same file in the same size and so has it at once.
    property url ahead
    Image { visible: false; asynchronous: true; source: root.ahead; sourceSize: Qt.size(root.width, root.height) }

    // Loads the incoming picture before anything moves, so a transition never starts on a blank.
    Image {
        id: probe
        source: root.to
        visible: false
        asynchronous: true
        cache: true
        sourceSize: Qt.size(root.width, root.height)
        onStatusChanged: root.tryStart()
    }

    NumberAnimation {
        id: anim
        target: root
        property: "p"
        from: 0; to: 1
        easing.type: Easing.InOutCubic
        onFinished: root.finish()
    }
    // The old picture stays until the new one is certainly drawn underneath.
    Timer { id: settle; interval: 120; onTriggered: { root.running = false; root.finishing = false; root.p = 0 } }

    Image {
        id: base
        anchors.fill: parent
        source: root.from
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: true
        sourceSize: Qt.size(root.width, root.height)
        scale: root.running && root.kind === "zoom" ? 1 + 0.07 * root.p : 1
        opacity: root.running && root.kind === "zoom" ? 1 - root.p : 1
    }

    // ---- The incoming picture, shown by whichever transition is running
    Item {
        id: fx
        anchors.fill: parent
        visible: root.running

        component Pic: Image {
            source: root.to
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: true
            sourceSize: Qt.size(root.width, root.height)
        }

        // the ten shaders
        Loader {
            anchors.fill: parent
            active: root.running && root.fancy > 0
            sourceComponent: ShaderEffect {
                property var older: base
                property var newer: probe
                property real p: root.p
                property real kind: root.fancy
                property real seed: root.seed
                property real oldRatio: base.implicitWidth / Math.max(1, base.implicitHeight)
                property real newRatio: probe.implicitWidth / Math.max(1, probe.implicitHeight)
                property vector2d size: Qt.vector2d(Math.max(1, width), Math.max(1, height))
                property vector2d at: Qt.vector2d(root.ox, root.oy)
                blending: false
                fragmentShader: Qt.resolvedUrl("shaders/wallpaper.frag.qsb")
            }
        }
        // fade and zoom
        Pic {
            anchors.fill: parent
            visible: root.kind === "fade" || root.kind === "zoom"
            opacity: root.p
            scale: root.kind === "zoom" ? 1.04 - 0.04 * root.p : 1
        }
        // wipes and the opening from the middle
        Item {
            id: wipe
            visible: root.kind.startsWith("wipe") || root.kind === "open"
            clip: true
            readonly property real q: root.p
            x: root.kind === "wipe-r" ? root.width * (1 - q) : (root.kind === "open" ? root.width * (1 - q) / 2 : 0)
            y: root.kind === "wipe-d" ? root.height * (1 - q) : 0
            width: (root.kind === "wipe-u" || root.kind === "wipe-d") ? root.width : root.width * q
            height: (root.kind === "wipe-u" || root.kind === "wipe-d") ? root.height * q : root.height
            Pic { x: -wipe.x; y: -wipe.y; width: root.width; height: root.height }
        }
        // a circle growing from the picked point
        Item {
            id: circle
            anchors.fill: parent
            visible: root.kind === "circle"
            Pic {
                id: circPic
                anchors.fill: parent
                layer.enabled: circle.visible
                layer.effect: MultiEffect {
                    maskEnabled: true
                    maskSource: circMask
                    maskThresholdMin: 0.5
                    maskSpreadAtMin: 1.0
                }
            }
            Item {
                id: circMask
                anchors.fill: parent
                layer.enabled: circle.visible
                visible: false
                readonly property real cx: root.ox * root.width
                readonly property real cy: root.oy * root.height
                readonly property real reach: Math.hypot(Math.max(cx, root.width - cx), Math.max(cy, root.height - cy))
                Rectangle {
                    readonly property real r: circMask.reach * root.p
                    x: circMask.cx - r; y: circMask.cy - r
                    width: 2 * r; height: 2 * r; radius: r
                    color: "black"
                }
            }
        }
        // blinds: vertical strips opening one after another
        Repeater {
            model: root.kind === "blinds" ? root.blindCount : 0
            delegate: Item {
                id: strip
                required property int index
                readonly property real w: root.width / root.blindCount
                readonly property real q: Math.max(0, Math.min(1, (root.p - (index / root.blindCount) * 0.5) / 0.5))
                x: index * w; y: 0
                width: w + 1; height: root.height * q
                clip: true
                Pic { x: -strip.x; y: 0; width: root.width; height: root.height }
            }
        }
    }

    // ---- The video. It stays while it fades, so a change never starts with a jump.
    property string playing: ""
    onVideoChanged: if (video !== "") playing = video; else if (!film.item || film.item.opacity === 0) playing = ""
    Loader {
        id: film
        anchors.fill: parent
        active: root.playing !== ""
        source: Qt.resolvedUrl("WallpaperVideo.qml")          // by name: without Qt Multimedia the picture still shows
        onLoaded: {
            item.source = Qt.binding(() => root.playing === "" ? "" : "file://" + root.playing)
            item.on = Qt.binding(() => root.video === root.playing && !root.running && !root.arm)
            item.paused = Qt.binding(() => root.paused)
            item.gone.connect(() => { if (root.video === "") root.playing = "" })
        }
    }
}
