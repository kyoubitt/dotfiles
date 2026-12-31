import QtQuick

// A round glass with liquid in it: the battery panel's level, and what rises in a bubble while it is held. Calm unless something moves it.
Liquid {
    id: root
    property bool stirred: false
    lap: 2600; beat: 0.6
    moving: stirred && level > 0 && level < 1 && BarStyle.motion !== "off"
    wave: width * (stirred ? 0.045 : 0.02)
    Behavior on wave { NumberAnimation { duration: BarStyle.ms(600) } }
}
