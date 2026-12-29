import QtQuick

// One Material Symbol by its name.
Text {
    property string name
    property real size: 20
    property real fill: 0
    text: name
    color: Look.text
    font.family: "Material Symbols Rounded"; font.pixelSize: size
    font.variableAxes: ({ FILL: fill, wght: 400, opsz: Math.max(20, Math.min(48, size)) })
    renderType: Text.NativeRendering
    horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
}
