import QtQuick
import QtMultimedia

// Loaded only when a video or a song is looked at, so the window itself stays light.
Item {
    id: root
    property string path
    property bool sound: false
    property bool running: true
    onRunningChanged: if (!running) mp.stop()
    MediaPlayer { id: mp; source: root.path === "" ? "" : Desk.url(root.path); videoOutput: vo; audioOutput: ao; onSourceChanged: if (root.running) play() }
    AudioOutput { id: ao }
    VideoOutput { id: vo; anchors.fill: parent; anchors.bottomMargin: 40; visible: !root.sound }
    Icon { visible: root.sound; anchors.centerIn: parent; name: "music_note"; size: 110; fill: 1; color: Look.accent }
    Txt { visible: mp.error !== MediaPlayer.NoError; anchors.centerIn: parent; text: "This can't be played here"; color: Look.subtext }
    Row {
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: 36; spacing: 10
        Btn { icon: mp.playing ? "pause" : "play_arrow"; onTapped: mp.playing ? mp.pause() : mp.play() }
        Item {
            id: rail
            width: parent.width - 130; height: 36
            Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 6; radius: 3; color: Look.cardHigh; Rectangle { width: parent.width * (mp.duration > 0 ? mp.position / mp.duration : 0); height: 6; radius: 3; color: Look.accent } }
            MouseArea { anchors.fill: parent; onPressed: m => mp.position = m.x / width * mp.duration; onPositionChanged: m => mp.position = Math.max(0, Math.min(1, m.x / width)) * mp.duration }
        }
        Txt { height: 36; readonly property int s: Math.floor(mp.position / 1000); text: Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0"); color: Look.subtext }
    }
}
