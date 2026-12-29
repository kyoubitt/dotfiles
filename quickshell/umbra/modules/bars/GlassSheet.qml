import QtQuick

// Umbra's one shape in clear glass: a sheet that belongs to a screen edge and blends into it. The item's size is the
// sheet's body; the flares are drawn outside it. Tabs, popups, side panels, the volume pill and messages are all this.
// GlassPane is the same glass for what floats on its own.
Item {
    id: root

    property string edge: "top"            // top, bottom, left or right
    property color color: BarStyle.glass
    property color glow: "transparent"     // a light on the glass, strongest at the edge
    property real glowDeep: 1000
    property bool bare: false              // draws nothing, for a sheet that floats for a moment
    property real radius: BarStyle.radiusSheet
    property real flare: BarStyle.flare
    // the sheet starts (left, or top on a side edge) or ends in a screen corner: it then flares down that side as well
    property bool cornerStart: false
    property bool cornerEnd: false
    // how much of the same sheet another window draws, nearer the edge and further from it
    property real before: 0
    property real after: 0

    readonly property bool sideways: edge === "left" || edge === "right"
    readonly property real along: sideways ? height : width
    readonly property real deep: before + (sideways ? width : height) + after
    readonly property real r: Math.max(0, Math.min(radius, deep / 2, along / 2))
    readonly property real f: Math.max(0, Math.min(flare, deep - r))
    readonly property real tail: after > 0 || !(cornerStart || cornerEnd) ? 0 : f       // room for flares past the far end

    // The last blur shape of a movement can get lost on its way to the compositor, and the sheet's last strip stays sharp.
    // So when it rests, SheetBlur says it twice more, and a few frames are drawn with a change nobody can see.
    property int still: 0
    onWidthChanged: { still = 0; rest.restart() }
    onHeightChanged: { still = 0; rest.restart() }
    onXChanged: { still = 0; rest.restart() }
    onYChanged: { still = 0; rest.restart() }
    Timer { id: rest; interval: 70; repeat: true; onTriggered: if (++root.still >= 5) stop() }

    ShaderEffect {
        readonly property real a0: root.cornerStart ? 0 : root.f
        readonly property real a1: root.cornerEnd ? 0 : root.f
        visible: !root.bare && root.width >= 1 && root.height >= 1
        x: root.sideways ? (root.edge === "right" ? -root.tail : 0) : -a0
        y: root.sideways ? -a0 : (root.edge === "bottom" ? -root.tail : 0)
        width: root.width + (root.sideways ? root.tail : a0 + a1)
        height: root.height + (root.sideways ? a0 + a1 : root.tail)
        property color tint: root.color
        property vector2d size: Qt.vector2d(width, height)
        property vector2d body: Qt.vector2d(root.along, root.deep)
        property vector2d start: Qt.vector2d(-a0, root.before)
        property vector2d corners: Qt.vector2d(root.cornerStart ? 1 : 0, root.cornerEnd ? 1 : 0)
        property real side: ({ top: 0, bottom: 1, left: 2, right: 3 })[root.edge] ?? 0
        property real radius: root.r
        property real flare: Math.max(0.01, root.f)
        property real bevel: 22
        property real rim: BarStyle.rim + root.still * 0.0005
        property color glow: root.glow
        property real glowDeep: root.glowDeep
        fragmentShader: Qt.resolvedUrl("shaders/sheet.frag.qsb")
    }
}
