import QtQuick
import qs.modules.music

// The playing song's artists as links, like Spotify's: each name opens its artist page (underlined on hover).
// Falls back to plain text when the names carry no ids (another app playing). Too long for the room: cut with "…".
Item {
    id: root
    property var artists: []          // [{ name, id, uri }]
    property string fallback: ""      // the plain artist line, shown when no ids are known
    property int size: 16
    property color color: OrbitStyle.sub
    property color hoverColor: OrbitStyle.text
    signal opened()                   // after a click (a full-screen view closes itself on it)
    readonly property var linked: (root.artists ?? []).filter(a => a?.name)
    readonly property bool usable: linked.length > 0 && linked.every(a => a.id)
    height: 24
    clip: true

    Label { visible: !root.usable; width: parent.width; height: parent.height; text: root.fallback; size: root.size; color: root.color }

    Row {
        id: row
        visible: root.usable
        height: parent.height
        Repeater {
            model: root.usable ? root.linked : []
            delegate: Row {
                id: link
                required property var modelData
                required property int index
                height: row.height
                // the last name that doesn't fit is cut, the ones after it hidden
                readonly property real room: Math.max(0, root.width - x)      // (past the edge: zero wide, clipped)
                Label {
                    id: nameText
                    width: Math.min(implicitWidth, Math.max(0, link.room - (link.index < root.linked.length - 1 ? 12 : 0)))
                    height: parent.height
                    text: link.modelData.name; size: root.size
                    font.underline: hit.hovered
                    color: hit.hovered ? root.hoverColor : root.color
                    Hit { id: hit; anchors.fill: parent
                        onTapped: { MusicStore.go("artist", { id: link.modelData.id, uri: link.modelData.uri || ("spotify:artist:" + link.modelData.id), name: link.modelData.name, images: [] }); root.opened() } }
                }
                Label { id: comma; height: parent.height; text: link.index < root.linked.length - 1 ? ", " : ""; size: root.size; color: root.color }
            }
        }
    }
}
