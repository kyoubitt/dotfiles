import QtQuick
import qs.modules.music

// The one text type: Inter, and Inter Display from 20 px. Set `size`, not font.pixelSize (a font binding that reads
// font.pixelSize loops). Never scale or rotate it: glyphs are drawn natively, on whole pixels.
Text {
    property int size: 16
    color: OrbitStyle.text
    font.family: size >= 20 ? "Inter Display" : "Inter"
    font.pixelSize: size
    font.weight: size >= 20 ? 650 : 500
    font.letterSpacing: size >= 28 ? -0.6 : size >= 20 ? -0.2 : 0
    font.features: ({ "tnum": 1 })
    font.hintingPreference: Font.PreferNoHinting
    renderType: size >= 40 ? Text.CurveRendering : Text.NativeRendering
    verticalAlignment: Text.AlignVCenter
    elide: Text.ElideRight
    textFormat: Text.PlainText
}
