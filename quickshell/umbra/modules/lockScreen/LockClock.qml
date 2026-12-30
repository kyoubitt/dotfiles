import QtQuick
import qs.services
import qs.modules.common

// Clock and date of the lock screen and the power menu, the ones of the login screen.
Item {
    id: root
    property real k: 1                      // 1 on a screen 1080 high
    property string greeting: ""            // can stand in place of the date for a while
    property real hello: 0
    readonly property var parts: DateTime.time.split(" ")          // "14:05", "14:05:09" or "2:05 PM"
    width: face.width + (half.visible ? half.width + 16 * k : 0); height: 216 * k

    ClockFace { id: face; size: 150 * root.k; time: root.parts[0].split(":").slice(0, 2).join(":"); first: ScreenColors.text; second: ScreenColors.mid }
    LockText { id: half; visible: text !== ""; x: face.width + 16 * root.k; y: face.height - baselineOffset; text: root.parts[1] ?? ""; color: ScreenColors.mid; font.pixelSize: Math.round(32 * root.k) }
    LockText { x: Math.round((face.width - width) / 2); y: Math.round(212 * root.k - baselineOffset); opacity: 1 - Math.min(1, root.hello * 2); text: Qt.locale().toString(DateTime.clock.date, "dddd, d MMMM"); font.pixelSize: Math.round(25 * root.k) }
    LockText { x: Math.round((face.width - width) / 2); y: Math.round(212 * root.k - baselineOffset + 6 * (1 - root.hello)); visible: opacity > 0; opacity: Math.max(0, root.hello * 2 - 1); text: root.greeting; font.pixelSize: Math.round(25 * root.k) }
}
