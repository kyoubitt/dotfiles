import QtQuick
import qs.modules.common

// The shell's text recipe, chosen by eye from nine side by side at 1x: curves without hinting. Hinting pulls the strokes
// onto whole pixels, which looks stepped and grainy on a 1080p screen; the distance field is soft and fringed.
Text {
    id: root
    // read through a plain property: a font binding that reads font.pixelSize itself loops
    readonly property int px: font.pixelSize
    color: BarStyle.text
    renderType: Text.CurveRendering
    // nothing softens what is behind clear glass, so the words carry a little shade of their own
    style: BarStyle.clear ? Text.Raised : Text.Normal
    styleColor: BarStyle.pale ? "#66ffffff" : "#99000000"
    font.family: Appearance.face
    font.pixelSize: BarStyle.fontSize
    font.variableAxes: BarStyle.axes
    font.weight: px <= 13 && BarStyle.axes.ROND ? Font.Normal : Font.Medium
    font.hintingPreference: Font.PreferNoHinting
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
