import QtQuick
import org.kde.kirigami as Kirigami
import qs.services

// An app's icon by name, by path, or as "umbra:<name>" for one the shell draws itself.
Item {
    id: root
    property string icon: ""
    property int iconSize: 24
    readonly property string found: icon.startsWith("umbra:") ? AppSearch.drawnIcon(icon.slice(6), WallustTheme.accent) : AppSearch.resolveIcon(icon, plain)
    readonly property string plain: "application-x-executable"
    readonly property bool drawn: /^(file:|data:)/.test(found)
    // a picture that cannot be read now (busy disk, a theme being written) gets a few more chances
    property int failed: 0
    property bool resting: false
    onFoundChanged: { failed = 0; resting = false }
    implicitWidth: iconSize; implicitHeight: iconSize

    Image {
        anchors.fill: parent; visible: root.drawn && !root.resting
        source: visible ? root.found : ""; sourceSize: Qt.size(root.iconSize, root.iconSize)
        fillMode: Image.PreserveAspectFit; smooth: true; mipmap: true
        onStatusChanged: if (status === Image.Error) { root.resting = true; if (root.failed++ < 4) again.restart() }
    }
    Timer { id: again; interval: 1500; onTriggered: root.resting = false }
    Kirigami.Icon {
        anchors.fill: parent; visible: !root.drawn || root.resting
        source: root.drawn ? root.plain : root.found; fallback: root.plain; roundToIconSize: false
    }
}
