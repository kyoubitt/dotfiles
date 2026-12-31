import QtQuick
import QtQuick.Effects
import qs.services
import qs.modules.common
import qs.modules.bars
import "../bars/core"
import "../bars/core/reusables/media"

// The words of the song that is playing, drawn by ilyamiro's lyrics view: the sung line big and bright, the lines
// around it fading with distance, gliding up as the song goes, with a soft fade at the top and bottom edge.
// A bigger card shows more lines at the same text size.
CardFrame {
    id: root
    // straight on the wallpaper; a bigger card is really bigger, not magnified
    bare: true
    readonly property real grow: WidgetRegistry.scaleOf("lyrics")
    implicitWidth: Math.round(380 * grow); implicitHeight: Math.round(226 * grow)

    readonly property bool playing: NowPlaying.isPlaying
    readonly property string title: NowPlaying.player?.trackTitle ?? ""

    // his view reads the shared `Lyrics` singleton, which only fetches while somebody is subscribed
    Component.onCompleted: Lyrics.subscribe()
    Component.onDestruction: Lyrics.unsubscribe()

    // Ctrl and the wheel: the words a tenth of a second earlier or later, kept for this song
    MouseArea {
        anchors.fill: parent; acceptedButtons: Qt.NoButton
        onWheel: w => { if (!(w.modifiers & Qt.ControlModifier)) { w.accepted = false; return } Lyrics.nudge(w.angleDelta.y > 0 ? 0.1 : -0.1); told.restart() }
    }
    Timer { id: told; interval: 1500 }

    Item {
        id: stage
        anchors.fill: parent
        layer.enabled: true
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: fade
            maskThresholdMin: 0.0
            maskSpreadAtMin: 0.0
        }

        LyricsView {
            anchors.fill: parent
            alignment: "left"
            sideMargin: 4
            baseActiveFont: 24
            lineHeight: 34
            lineSpacing: 8
            activeLineColor: "#ffffff"
            inactiveLineColor: Qt.rgba(1, 1, 1, 0.9)
            inactiveOpacity: 0.42
            fontFamily: Appearance.face
        }
    }
    // the edge fade: opaque in the middle, clear at the top and bottom
    Rectangle {
        id: fade
        anchors.fill: parent
        visible: false
        layer.enabled: true
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, 0) }
            GradientStop { position: 0.18; color: "#000000" }
            GradientStop { position: 0.82; color: "#000000" }
            GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0) }
        }
    }

    BarText {
        anchors { right: parent.right; top: parent.top } visible: told.running
        text: Lyrics.shift === 0 ? "In time" : Math.abs(Lyrics.shift).toFixed(1) + " s " + (Lyrics.shift > 0 ? "earlier" : "later")
        color: "#ffffff"; font.pixelSize: 14
    }

    // only while the widgets are being arranged: on the desktop a song without words leaves nothing behind
    BarText {
        anchors.centerIn: parent
        visible: !Lyrics.hasLyrics && BarState.board
        text: root.title.length === 0 ? "Lyrics" : Lyrics.loading ? "Finding the words…" : "No lyrics for this song"
        color: Qt.rgba(1, 1, 1, 0.7); font.pixelSize: 14
    }
}
