import QtQuick
import QtQuick.Shapes

// A filled weather sign, drawn from what Weather.kind() says about the sky, so all of them belong together.
Item {
    id: root
    property var kind: null
    property bool night: false
    property real size: 28
    implicitWidth: size
    implicitHeight: size

    readonly property real cloud: kind?.cloud ?? 1
    readonly property bool rain: (kind?.rain ?? 0) > 0
    readonly property bool snow: (kind?.snow ?? 0) > 0
    readonly property bool storm: (kind?.storm ?? 0) > 0
    readonly property bool fog: (kind?.fog ?? 0) > 0
    readonly property bool falls: rain || snow || storm || fog
    readonly property bool open: cloud < 0.2 && !falls                 // nothing in front of the sun
    readonly property bool peeks: !open && cloud < 0.7 && !falls       // the sun looks over the cloud
    readonly property bool full: cloud >= 1 && !falls                  // a second cloud behind

    component Cloud: Shape {
        id: puff
        property color light: "#ffffff"
        property color shade: "#c5cfde"
        width: 48; height: 48
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeWidth: -1
            fillGradient: LinearGradient {
                x1: 24; y1: 9; x2: 24; y2: 38
                GradientStop { position: 0; color: puff.light }
                GradientStop { position: 1; color: puff.shade }
            }
            PathSvg { path: "M14 38 A9 9 0 0 1 13 20.1 A12 12 0 0 1 36 18.5 A9.8 9.8 0 0 1 35 38 Z" }
        }
    }

    // everything is drawn on 48 x 48
    Item {
        width: 48; height: 48
        scale: root.size / 48
        transformOrigin: Item.TopLeft

        // ---- sun or moon
        Item {
            visible: root.open || root.peeks
            width: 48; height: 48
            scale: root.open ? 1 : 0.72
            x: root.open ? 0 : 9; y: root.open ? 0 : -9

            Repeater {
                model: root.night ? 0 : 8
                Rectangle {
                    required property int index
                    x: 22; y: 2; width: 4; height: 7; radius: 2
                    color: "#ffc043"
                    transform: Rotation { origin.x: 2; origin.y: 22; angle: index * 45 }
                }
            }
            Rectangle {
                visible: !root.night
                x: 13; y: 13; width: 22; height: 22; radius: 11
                gradient: Gradient { GradientStop { position: 0; color: "#ffdc73" } GradientStop { position: 1; color: "#ffaa33" } }
            }
            Shape {
                visible: root.night
                width: 48; height: 48
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeWidth: -1
                    fillGradient: LinearGradient {
                        x1: 24; y1: 7; x2: 24; y2: 41
                        GradientStop { position: 0; color: "#fff3cf" }
                        GradientStop { position: 1; color: "#e9cf8e" }
                    }
                    PathSvg { path: "M22 7 A17 17 0 1 0 41 27 A14 14 0 0 1 22 7 Z" }
                }
            }
        }

        // ---- clouds
        Cloud { visible: root.full; x: 9; y: -6; scale: 0.72; light: "#aab5c6"; shade: "#8793a8" }
        Cloud {
            visible: !root.open
            y: root.falls ? -7 : root.peeks || root.full ? 4 : 1
            x: root.peeks || root.full ? -3 : 0
            scale: root.falls ? 0.94 : root.peeks || root.full ? 0.88 : 1
            light: root.storm ? "#c9d2e0" : "#ffffff"; shade: root.storm ? "#8995ab" : "#c5cfde"
        }

        // ---- what falls out of them
        Repeater {
            model: root.fog ? [[9, 35, 30], [14, 42, 24]] : []
            Rectangle { required property var modelData; x: modelData[0]; y: modelData[1]; width: modelData[2]; height: 4; radius: 2; color: "#b9c4d4" }
        }
        Repeater {
            model: root.storm ? (root.falls && (root.rain || root.snow) ? [11, 35] : []) : root.rain || root.snow ? [12, 23, 34] : []
            Item {
                required property var modelData
                required property int index
                readonly property bool flake: root.snow && (!root.rain || index === 1)
                x: modelData; y: index === 1 ? 36 : 33
                Rectangle { visible: !parent.flake; width: 4.4; height: 11; radius: 2.2; rotation: 18; color: "#5fb2ff" }
                Rectangle { visible: parent.flake; x: -1; y: 2; width: 6.4; height: 6.4; radius: 3.2; color: "#e6f2ff" }
            }
        }
        Shape {
            visible: root.storm
            width: 48; height: 48
            preferredRendererType: Shape.CurveRenderer
            ShapePath { strokeWidth: -1; fillColor: "#ffc93c"; PathSvg { path: "M26 25 L17 37 L23 37 L20.5 47 L31.5 33.5 L25 33.5 L28.5 25 Z" } }
        }
    }
}
