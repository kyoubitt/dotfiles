pragma ComponentBehavior: Bound

import QtQuick
import qs.modules.common

// The picker's row of leaning slices, without an end: the last picture stands left of the first. `index` counts on for ever
// and the picture is what is left after dividing by how many there are. A few slices more than fit are made once and used
// again for the next picture as they leave, so browsing builds nothing; each is one quad (shaders/slice.frag).
Item {
    id: root

    property var list: []
    property int index: 0                  // the one in the middle
    property real pos: 0                   // glides to it
    property string size: "medium"
    property real shown: 1
    property var urlOf: item => ""
    property var noteOf: item => ""
    property bool stars: true
    property color ground: "#141214"
    signal go(k: int)
    signal use(x: real, y: real)
    signal away()

    readonly property int n: list.length
    readonly property real tall: Math.round(height * (({ small: 0.34, large: 0.56 })[size] ?? 0.44))
    readonly property real wide: Math.round(Math.min(width * (width < 820 ? 0.62 : 0.5), tall * 1.95))
    readonly property real thin: Math.round(Math.max(46, tall * 0.24))
    readonly property real lean: Math.round(tall * 0.122)
    readonly property int gap: 7
    readonly property int middle: Math.round(pos)
    readonly property int half: Math.ceil((width - wide) / 2 / (thin + gap)) + 2       // two more on each side are loaded ahead
    readonly property int before: Math.min(half, Math.floor((n - 1) / 2))                // no picture twice when there are few
    readonly property int after: Math.min(half, Math.floor(n / 2))
    readonly property var item: n > 0 ? list[mod(index, n)] : null
    function mod(a: int, b: int): int { return b > 0 ? (a % b + b) % b : 0 }
    function centreOf(d: real): real {
        const a = Math.abs(d), first = wide / 2 + gap + thin / 2
        return (d < 0 ? -1 : 1) * (a <= 1 ? a * first : first + (a - 1) * (thin + gap))
    }
    function widthOf(d: real): real { return thin + (wide - thin) * Math.max(0, 1 - Math.abs(d)) }
    // the slice under a point of `band`, NaN for none
    function at(x: real, y: real): real {
        const q = x - width / 2 + lean * (y / tall - 0.5)
        for (let k = middle - before; k <= middle + after; k++) if (Math.abs(q - centreOf(k - pos)) <= widthOf(k - pos) / 2) return k
        return NaN
    }

    Item {
        id: band
        width: root.width; height: root.tall
        y: Math.round((root.height - height) / 2 + (1 - root.shown) * 24)
        opacity: root.shown
        visible: root.n > 0

        Repeater {
            model: 2 * root.half + 1
            delegate: Item {
                id: sl
                required property int index
                readonly property int k: root.middle - root.half + root.mod(index - root.middle + root.half, 2 * root.half + 1)
                readonly property real d: k - root.pos
                readonly property bool there: root.n > 0 && k >= root.middle - root.before && k <= root.middle + root.after
                readonly property var item: there ? root.list[root.mod(k, root.n)] : null
                visible: there && x < root.width && x + width > 0
                width: root.widthOf(d) + root.lean; height: root.tall
                x: root.width / 2 + root.centreOf(d) - width / 2

                Image {
                    id: pic
                    visible: false
                    source: sl.item ? root.urlOf(sl.item) : ""
                    asynchronous: true; cache: false
                    // the same picture, sharper: the old one stays until it is there
                    retainWhileLoading: true
                    property string of: ""
                    onStatusChanged: {
                        const now = sl.item?.path ?? ""
                        if (status === Image.Ready) { if (of !== now) glass.has = 0; of = now; if (glass.has < 1) come.restart() }
                        else if (of !== now) { come.stop(); glass.has = 0; of = "" }
                    }
                }
                ShaderEffect {
                    id: glass
                    anchors.fill: parent
                    property var picture: pic
                    property vector2d size: Qt.vector2d(width, height)
                    property vector2d full: Qt.vector2d(root.wide + root.lean, root.tall)
                    property real lean: root.lean
                    property real radius: BarStyle.radiusSmall
                    property real ratio: pic.implicitWidth / Math.max(1, pic.implicitHeight)
                    property real has: 0
                    readonly property bool lit: mouse.containsMouse && mouse.over === sl.k
                    property real dark: Math.min(1, Math.abs(sl.d)) * (lit ? 0.12 : 0.4)
                    property real open: Math.max(0, 1 - Math.abs(sl.d))
                    property color ground: root.ground
                    property color line: BarStyle.accent
                    fragmentShader: Qt.resolvedUrl("shaders/slice.frag.qsb")
                    NumberAnimation { id: come; target: glass; property: "has"; to: 1; duration: BarStyle.ms(120) }
                }
                Rectangle {
                    visible: sl.item?.video ?? false
                    anchors.horizontalCenter: parent.horizontalCenter; anchors.horizontalCenterOffset: root.lean / 2 - 10; y: 12
                    width: 28; height: 28; radius: 14; color: "#a6000000"
                    BarIcon { anchors.centerIn: parent; name: "play_arrow"; size: 18; fill: 1; color: "#ffffff" }
                }
                // the wallpaper in use
                Rectangle {
                    visible: sl.item?.path === WallpaperState.current && Math.abs(sl.d) > 0.5
                    anchors.horizontalCenter: parent.horizontalCenter; anchors.horizontalCenterOffset: -root.lean / 2 + 8; y: parent.height - 20
                    width: 8; height: 8; radius: 4; color: BarStyle.accent
                }
            }
        }
        MouseArea {
            id: mouse
            anchors.fill: parent
            hoverEnabled: true
            readonly property real over: containsMouse ? root.at(mouseX, mouseY) : NaN
            cursorShape: isNaN(over) ? Qt.ArrowCursor : Qt.PointingHandCursor
            onClicked: e => {
                const k = root.at(e.x, e.y)
                if (isNaN(k)) root.away()
                else if (k !== root.index) root.go(k)
                else root.use(0.5, 0.5)
            }
        }
        // the name, once for the slice in the middle
        Item {
            id: words
            readonly property real open: Math.max(0, 1 - 3 * Math.abs(root.pos - root.index))
            visible: open > 0 && root.item !== null
            opacity: open
            x: (root.width - root.wide) / 2; width: root.wide; height: parent.height
            Column {
                x: 26 - root.lean / 2 + 12; width: parent.width - 120; spacing: 1
                anchors { bottom: parent.bottom; bottomMargin: 16 }
                BarText { width: parent.width; elide: Text.ElideRight; text: root.item?.name ?? ""; font.pixelSize: BarStyle.px(20); font.weight: Font.DemiBold; color: "#ffffff" }
                BarText { width: parent.width; elide: Text.ElideRight; text: root.item ? root.noteOf(root.item) : ""; font.pixelSize: BarStyle.px(13); color: "#d9ffffff" }
            }
            BarButton {
                id: star
                readonly property bool lit: root.item !== null && WallpaperState.favourites.includes(root.item.path)
                visible: root.stars
                anchors { right: parent.right; rightMargin: 24 + root.lean / 2 - 12; bottom: parent.bottom; bottomMargin: 18 }
                tone: "plain"; width: 40; height: 40
                onTapped: WallpaperState.toggleFavourite(root.item.path)
                Rectangle { anchors.fill: parent; radius: BarStyle.radiusSmall; color: Qt.alpha(root.ground, 0.8); z: -1 }
                BarIcon { anchors.centerIn: parent; name: "star"; size: 22; fill: star.lit ? 1 : 0; color: star.lit ? BarStyle.accent : "#ffffff" }
            }
        }
    }
}
