import QtQuick
import qs.modules.common
import qs.modules.music

// The first time: what to make at Spotify, and one field.
Rectangle {
    id: root
    signal closeWindow()
    anchors.fill: parent
    color: OrbitStyle.page
    MouseArea { width: parent.width; height: OrbitStyle.bar; onPressed: root.Window.window?.startSystemMove(); onDoubleClicked: { const w = root.Window.window; if (w) w.maximized = !w.maximized } }
    WindowButtons { anchors { right: parent.right; top: parent.top; rightMargin: 12; topMargin: 10 } onCloseWindow: root.closeWindow() }
    function start(): void { const id = box.text.trim(); if (id === "") { box.input.forceActiveFocus(); return } Config.setNestedValue("music.clientId", id); MusicApi.signIn() }
    Column {
        anchors.centerIn: parent; width: 540
        Image { width: 48; height: 48; source: Qt.resolvedUrl("../../../assets/icons/orbit.svg"); sourceSize: Qt.size(96, 96); smooth: true }
        Item { width: 1; height: 16 }
        Label { height: 40; size: 28; text: "Connect Orbit to Spotify" }
        Label { width: parent.width; height: implicitHeight; wrapMode: Text.Wrap; elide: Text.ElideNone; lineHeight: 1.35; color: OrbitStyle.sub; text: "You need Spotify Premium and a free Spotify app of your own. You make it once." }
        Item { width: 1; height: 16 }
        Repeater {
            model: ["Open developer.spotify.com/dashboard and choose Create app", "As redirect URI, fill in http://127.0.0.1:8898/callback", "Tick Web API and save", "Copy the Client ID and paste it here"]
            Item { id: step; required property string modelData; required property int index; width: parent.width; height: 38
                Label { width: 24; height: 38; text: step.index + 1; color: OrbitStyle.faint }
                Label { x: 24; width: parent.width - 24; height: 38; text: step.modelData } }
        }
        Item { width: 1; height: 16 }
        Row {
            spacing: 8
            Field { id: box; width: 360; height: 48; hint: "Client ID"; text: MusicApi.clientId; input.onAccepted: root.start() }
            PushButton { main: true; height: 48; busy: MusicApi.busy; text: MusicApi.busy ? "Waiting for Spotify" : "Sign in"; onTapped: root.start() }
        }
        Label { visible: MusicApi.status !== ""; topPadding: 12; width: parent.width; height: implicitHeight; wrapMode: Text.Wrap; elide: Text.ElideNone; text: MusicApi.status; color: MusicApi.busy ? OrbitStyle.sub : OrbitStyle.danger }
    }
}
