import QtQuick
import qs.modules.common

// The shell's text recipe (measured in a lab window, see the commit message):
//  - Native rendering, never the distance-field default: SDF is 9 % heavier and has more grey edge pixels at 10-12 px.
//  - Full hinting up to 13 px: bytecode hinting gives whole-pixel advances, so every stem lands the same way.
//    Light hinting plus fractional glyph positions is what looked grainy. From 14 px on both look the same, so default.
//  - At 13 px full hinting rounds the x-height up (+17 % ink), so Regular there keeps the weight Medium had before.
Text {
    id: root
    // Full hinting makes Google Sans Flex uneven: its small bold letters drift apart, so it keeps the default.
    // read through a plain property: a font binding that reads font.pixelSize itself loops
    readonly property int px: font.pixelSize
    color: BarStyle.text
    renderType: Text.NativeRendering
    // nothing softens what is behind clear glass, so the words carry a little shade of their own
    style: BarStyle.clear ? Text.Raised : Text.Normal
    styleColor: BarStyle.pale ? "#66ffffff" : "#99000000"
    font.family: Appearance.font.family.expressive
    font.pixelSize: BarStyle.fontSize
    font.variableAxes: BarStyle.axes
    font.weight: px <= 13 && BarStyle.axes.ROND ? Font.Normal : px === 13 ? Font.Normal : Font.Medium
    font.hintingPreference: px <= 13 && !BarStyle.axes.ROND ? Font.PreferFullHinting : Font.PreferDefaultHinting
    lineHeightMode: Text.FixedHeight
    lineHeight: 2 * Math.ceil(font.pixelSize * 1.3 / 2)
    verticalAlignment: Text.AlignVCenter
    // Words stand in the middle by their capitals, like the icons beside them, not by a line that keeps room for tails.
    // Worked out after the text is laid out: a binding here would loop through the font.
    property int drop: 0
    function seat(): void { drop = Math.round(lineHeight / 2 - baselineOffset + px * 0.35) }
    onBaselineOffsetChanged: Qt.callLater(seat)
    onLineHeightChanged: Qt.callLater(seat)
    Component.onCompleted: seat()
    transform: Translate { y: root.drop }
    // Whole, even pixel size so centring inside a capsule never lands on a half pixel. Only for one-line text:
    // elided or wrapped text takes the width its parent gives it.
    readonly property bool snapped: elide === Text.ElideNone && wrapMode === Text.NoWrap
    width: snapped ? 2 * Math.ceil(implicitWidth / 2) : implicitWidth
    height: 2 * Math.ceil(implicitHeight / 2)
}
