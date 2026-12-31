import QtQuick
// the eclipse in the corner of another screen: how far it is, and the way back to it
Tap {
    width: 208; height: 44; onAct: App.page = "eclipse"
    Accessible.name: "Progress"
    Moon { width: 34; height: 34; much: App.done; anchors.verticalCenter: parent.verticalCenter }
    Column { x: 46; width: 170; anchors.verticalCenter: parent.verticalCenter; spacing: 1
        T { width: parent.width; elide: Text.ElideRight; text: App.waiting ? "Apps are in" : App.error ? "Stopped" : "Installing"; font.weight: 600 }
        T { width: parent.width; elide: Text.ElideRight; text: App.waiting ? "Waiting for your choices" : App.error ? "Needs a look" : App.count || App.title(App.step); font.pixelSize: 12; color: Look.sub } }
}
