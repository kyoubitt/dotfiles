import QtQuick
import qs.modules.bars

// One tile of the lock panel. `go` is how far the sides are out, `turn` its place in the row: they arrive one by one.
Rectangle {
    property real go: 1
    property int turn: 0
    readonly property real here: Math.max(0, Math.min(1, go * 2.2 - 0.6 - turn * 0.18))
    radius: BarStyle.radiusLarge
    color: BarStyle.card
    opacity: here
    transform: Translate { y: 18 * (1 - here) }
}
