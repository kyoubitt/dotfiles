import QtQuick
import qs.modules.common
import qs.modules.bars

// The fingerprint reader with what it has to say, on the clock and in the panel. Nothing without a reader.
FingerReader {
    required property var lock
    readonly property string st: lock.fingerprint
    property string last: "ready"
    onStChanged: if (st !== "") last = st
    Component.onCompleted: if (st !== "") last = st
    opacity: st === "" ? 0 : 1; visible: opacity > 0
    Behavior on opacity { NumberAnimation { duration: 250 } }
    look: Config.options?.bars?.lock?.finger ?? "classic"
    family: LockTheme.fontFamily; textSize: 12; mood: last; misses: lock.misses; allowed: lock.maxMisses
    label: last === "off" ? "Fingerprint disabled" : last === "miss" ? "Fingerprint not recognized" : last === "ok" ? "Fingerprint recognized" : "Touch the sensor"
}
