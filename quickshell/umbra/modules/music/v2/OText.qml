import QtQuick

// Interface text for the new Orbit: Inter, whole-pixel sizes on the 4 px grid, hinted native glyphs with grayscale
// smoothing (crisp over see-through panels). Never scale or rotate this item, and never put it inside a layer.
Text {
    color: "#F2F2F2"
    font.family: "Inter"
    font.pixelSize: 14
    font.weight: Font.Medium
    font.hintingPreference: Font.PreferNoHinting      // measured: hinted native text draws coloured LCD fringes on see-through panels
    renderType: Text.NativeRendering
    verticalAlignment: Text.AlignVCenter
    elide: Text.ElideRight
}
