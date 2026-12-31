import QtQuick
import Quickshell
import qs.modules.music

// The average colour of a cover, for the top of a page. Transparent until it is known.
QtObject {
    id: root
    property string url: ""
    readonly property string file: { const s = CoverCache.src(root.url); return s.startsWith("file://") ? s : "" }
    readonly property ColorQuantizer q: ColorQuantizer { source: root.file; depth: 0; rescaleSize: 24 }
    readonly property color average: root.file !== "" && root.q.colors.length > 0 ? root.q.colors[0] : "transparent"
}
