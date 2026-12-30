import QtQuick
import qs.services
import qs.modules.common
import qs.modules.bars

// The clock of the lock screen and the power menu, laid out like serpantinum's (ClockFaceLockscreen by ilyamiro): the hours
// in the accent colour, the date below, everything scaled into its box of 420 by 200.
Item {
    id: root
    width: 420; height: 200
    readonly property var parts: DateTime.time.split(" ")          // "14:05", "14:05:09" or "2:05 PM"
    readonly property var digits: parts[0].split(":")

    // placed by their baselines, so a font with tall lines sits the same as any other
    component Cast: Text {
        id: cast
        font.family: BarStyle.displayFont; font.weight: Font.Bold; renderType: Text.CurveRendering
        Text { z: -1; y: 3; text: cast.text; font: cast.font; color: Qt.rgba(0, 0, 0, 0.32); renderType: cast.renderType }
    }
    Item {
        id: line
        width: hours.width + 30 + minutes.width + (half.visible ? half.width + 10 : 0); height: parent.height
        anchors.horizontalCenter: parent.horizontalCenter; scale: Math.min(1, root.width / width)
        Cast { id: hours; y: 130 - baselineOffset; text: root.digits[0]; color: BarStyle.accent; font.pixelSize: 128 }
        Cast { id: minutes; x: hours.width + 30; y: 130 - baselineOffset; text: root.digits[1] ?? ""; color: BarStyle.text; font.pixelSize: 128 }
        Cast { id: half; visible: text !== ""; x: minutes.x + minutes.width + 10; y: 130 - baselineOffset; text: root.parts[1] ?? ""; color: BarStyle.subtext; font.pixelSize: 30 }
    }
    // the date; a greeting can stand there for a while
    property string greeting: ""
    property real hello: 0
    Cast { anchors.horizontalCenter: parent.horizontalCenter; y: 188 - baselineOffset; opacity: 1 - Math.min(1, root.hello * 2); text: Qt.locale().toString(DateTime.clock.date, "dddd, d MMMM"); color: BarStyle.text; font.pixelSize: 22; font.weight: Font.Medium }
    Cast { anchors.horizontalCenter: parent.horizontalCenter; y: 188 - baselineOffset + 6 * (1 - root.hello); visible: opacity > 0; opacity: Math.max(0, root.hello * 2 - 1); text: root.greeting; textFormat: Text.PlainText; color: BarStyle.text; font.pixelSize: 24 }
}
