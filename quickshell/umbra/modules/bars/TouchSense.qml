import QtQuick

// Notices whether a finger or the pointer is being used on its parent (BarState.touch), so what only shows under a pointer
// can stay in sight for a finger. It takes nothing: every press still goes where it would.
Item {
    id: root
    TapHandler { parent: root.parent; acceptedDevices: PointerDevice.TouchScreen; onPressedChanged: BarState.touched() }
    // a touch is followed by a made-up pointer event, which is not the pointer coming back
    HoverHandler { parent: root.parent; acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad; onPointChanged: if (BarState.touch && hovered && Date.now() - BarState.touchedAt > 1200) BarState.touch = false }
}
