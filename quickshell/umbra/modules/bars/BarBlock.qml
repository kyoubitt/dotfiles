import QtQuick
import "core/bar"

// One bar block: his BarModule (pill plus face) for a block id, given the bar window facts the faces read.
Item {
    id: root

    property string blockId: ""
    property int barHeight: 34
    property var screen: null
    property bool revealed: true
    // inside a shared plate: no pill of its own
    property bool grouped: false

    readonly property alias module: mod
    readonly property bool own: ["left", "workspaces", "media", "timedate", "dnd", "clip", "wifi", "bt", "vol", "bat", "rec", "caps"].includes(blockId)
    width: own ? mine.width : mod.width
    height: barHeight
    visible: own ? mine.width > 0 : mod.moduleActive && mod.effectiveVisible && mod.width > 0
    property bool preview: false
    property var glow: null
    property bool alone: false

    BarItem { id: mine; visible: root.own; kind: root.own ? root.blockId : ""; barHeight: root.barHeight; preview: root.preview; glow: root.glow; alone: root.alone }

    QtObject {
        id: host
        readonly property var screen: root.screen
        readonly property int barHeight: root.barHeight
        readonly property string barPosition: "top"
        readonly property bool isRevealed: root.revealed
        readonly property bool isStartupReady: true
        readonly property bool isDataReady: true
        readonly property bool startupCascadeFinished: true
        readonly property bool positionChanging: false
        readonly property bool barConfigReady: true
        readonly property bool distinctPills: false
        readonly property real baseOffsetX: 0
        readonly property real baseOffsetY: 0
        readonly property real cornerRadius: 12
        readonly property bool visible: true
        readonly property real width: root.width
        readonly property real height: root.barHeight
        property bool fastPollerLoaded: false
        function s(v) { return Math.round(v) }
        function cs(v) { return Math.round(v) }
    }

    BarModule {
        id: mod
        moduleId: root.own ? "" : root.blockId
        barWindow: host
        isSolid: true
        isGrouped: root.grouped
        moduleActive: !root.own
    }
}
