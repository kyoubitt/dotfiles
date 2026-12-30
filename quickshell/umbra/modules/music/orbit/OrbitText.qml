import QtQuick

// Orbit's plain text; small sizes are drawn natively, large ones as curves.
Text {
    // read through a plain property: a font binding that reads font.pixelSize itself loops
    readonly property int px: font.pixelSize
    color: OrbitStyle.text
    renderType: px < 20 ? Text.NativeRendering : Text.CurveRendering
    font.family: "Inter"
    font.pixelSize: OrbitStyle.fontSize
    // small text a touch heavier and wider: thin stems fall between pixels
    font.weight: Font.Medium
    function spaceOut(): void { const ls = px <= 15 ? 0.2 : 0; if (px < 20 && font.letterSpacing !== ls) font.letterSpacing = ls }
    // deferred a tick: writing the font while px is being re-read is a binding loop
    onPxChanged: Qt.callLater(spaceOut)
    Component.onCompleted: Qt.callLater(spaceOut)
    font.hintingPreference: Font.PreferNoHinting      // measured: hinting causes coloured fringes (the grainy look) on see-through panels
    lineHeightMode: Text.FixedHeight
    lineHeight: 2 * Math.ceil(font.pixelSize * 1.3 / 2)
    verticalAlignment: Text.AlignVCenter
    // Whole, even pixel size so centring inside a capsule never lands on a half pixel. Only for one-line text:
    // elided or wrapped text takes the width its parent gives it.
    readonly property bool snapped: elide === Text.ElideNone && wrapMode === Text.NoWrap
    width: snapped ? 2 * Math.ceil(implicitWidth / 2) : implicitWidth
    height: 2 * Math.ceil(implicitHeight / 2)
}
