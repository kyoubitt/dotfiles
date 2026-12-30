import QtQuick
import Umbra.Windows

WindowView {
    property Item shot: null
    anchors.fill: parent
    window: shot?.win ?? 0; live: shot?.live ?? false; radius: shot?.radius ?? 0
}
