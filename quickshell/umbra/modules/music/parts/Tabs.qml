import QtQuick
import qs.modules.music

// A row of words, one of them picked. model: [{ v, l }]
Row {
    id: root
    property var model: []
    property string value: ""
    signal picked(string v)
    property int pad: 28                       // room beside each word, both sides together
    property int size: 16
    spacing: 4
    activeFocusOnTab: true
    Keys.onPressed: e => {
        const i = root.model.findIndex(m => String(m.v) === root.value)
        if (e.key === Qt.Key_Escape) focus = false
        else if (e.key === Qt.Key_Left || e.key === Qt.Key_Right) { const n = root.model[i + (e.key === Qt.Key_Left ? -1 : 1)]; if (n) root.picked(String(n.v)) }
        else return
        e.accepted = true
    }
    Repeater {
        model: root.model
        delegate: Rectangle {
            id: tab
            required property var modelData
            readonly property bool on: String(modelData.v) === root.value
            width: word.implicitWidth + root.pad; height: 36; radius: OrbitStyle.radius
            color: on ? (root.activeFocus ? OrbitStyle.track : OrbitStyle.picked) : hit.hovered ? OrbitStyle.hover : "transparent"
            Label { id: word; size: root.size; anchors.centerIn: parent; text: tab.modelData.l; color: tab.on || hit.hovered ? OrbitStyle.text : OrbitStyle.sub; elide: Text.ElideNone }
            Hit { id: hit; anchors.fill: parent; onTapped: root.picked(String(tab.modelData.v)) }
        }
    }
}
