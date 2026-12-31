import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import qs.services
import qs.modules.sounds

// What a recording draws on the screen: the eclipse closing over the area while it counts 3, 2, 1, then a thin frame of
// light round the area. The frame is strictly outside it, so it is never in the video.
Scope {
    id: root
    readonly property var want: BarTools.recordWant
    readonly property bool counting: BarTools.recordPhase === "counting"

    LazyLoader {
        active: root.counting
        PanelWindow {
            id: win
            readonly property rect r: root.want.box ? Qt.rect(root.want.box.x, root.want.box.y, root.want.box.width, root.want.box.height) : Qt.rect(0, 0, width, height)
            property real t: 0                                      // 0 to 3, seconds gone
            readonly property int left: Math.max(1, 3 - Math.floor(t))
            screen: Quickshell.screens.find(s => s.name === root.want.output) ?? Quickshell.screens[0]
            color: "transparent"; exclusionMode: ExclusionMode.Ignore
            anchors { left: true; right: true; top: true; bottom: true }
            WlrLayershell.layer: WlrLayer.Overlay; WlrLayershell.namespace: "quickshell:umbra-record"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
            NumberAnimation on t { from: 0; to: 3; duration: 3000; running: true; onFinished: win.go() }
            function go(): void { BarTools.recordNow() }

            Item {
                id: keys
                anchors.fill: parent; focus: true
                Component.onCompleted: forceActiveFocus()
                Keys.onPressed: e => { if (e.key === Qt.Key_Escape) BarTools.recordCancel(); else if ([Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter].includes(e.key)) win.go(); e.accepted = true }
            }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: win.go() }

            // the rest of the screen steps back
            readonly property color ink: Qt.rgba(0, 0, 0, 0.5)
            Rectangle { color: win.ink; width: parent.width; height: win.r.y }
            Rectangle { color: win.ink; y: win.r.y; width: win.r.x; height: win.r.height }
            Rectangle { color: win.ink; x: win.r.x + win.r.width; y: win.r.y; width: parent.width - x; height: win.r.height }
            Rectangle { color: win.ink; y: win.r.y + win.r.height; width: parent.width; height: parent.height - y }
            Rectangle { color: "#000000"; opacity: 0.25; x: win.r.x; y: win.r.y; width: win.r.width; height: win.r.height }

            // the sun, and the moon that has covered it when the count is over
            Item {
                id: sun
                readonly property real d: Math.max(64, Math.min(150, Math.min(win.r.width, win.r.height) * 0.5))
                readonly property real gone: win.t / 3
                x: Math.round(win.r.x + (win.r.width - d) / 2); y: Math.round(win.r.y + (win.r.height - d) / 2); width: d; height: d
                Repeater { model: 5; delegate: Rectangle { required property int index; anchors.centerIn: parent; width: sun.d + 10 + index * 10; height: width; radius: width / 2; color: "transparent"; border.width: 5; border.color: Qt.alpha(BarStyle.accent, 0.20 - index * 0.036) } }
                Rectangle { anchors.fill: parent; radius: width / 2; color: BarStyle.accent }
                ClippingRectangle {
                    anchors.fill: parent; radius: width / 2; color: "transparent"
                    Rectangle { width: sun.d - 6; height: width; radius: width / 2; y: 3; x: 3 + (sun.d + 4) * (1 - sun.gone); color: "#0b0b0d" }
                }
                BarText {
                    id: num
                    anchors.centerIn: parent; text: win.left; font.pixelSize: Math.round(sun.d * 0.42); font.weight: Font.Bold; color: "white"
                    style: Text.Raised; styleColor: "#80000000"
                    onTextChanged: { pop.restart(); Sounds.shot("tick") }
                    NumberAnimation { id: pop; target: num; property: "scale"; from: 1.25; to: 1; duration: BarStyle.ms(260); easing.type: Easing.OutCubic }
                }
            }
            GlassPane {
                anchors.horizontalCenter: sun.horizontalCenter
                y: Math.min(win.height - height - 16, win.r.height > sun.d + 150 ? sun.y + sun.d + 40 : win.r.y + win.r.height + 14)
                width: hint.width + 28; height: 34; radius: 17; color: BarStyle.surface
                BarText { id: hint; anchors.centerIn: parent; text: "Click to start now, Esc to cancel"; font.pixelSize: BarStyle.px(13) }
            }
        }
    }

    LazyLoader {
        active: (BarTools.recordPhase === "on" || BarTools.recordPhase === "paused") && root.want.mode === "area" && !!root.want.box
        PanelWindow {
            id: rim
            readonly property var b: root.want.box ?? ({ x: 0, y: 0, width: 0, height: 0 })
            readonly property bool held: BarTools.recordPhase === "paused"
            readonly property int out: 12
            screen: Quickshell.screens.find(s => s.name === root.want.output) ?? Quickshell.screens[0]
            color: "transparent"; exclusionMode: ExclusionMode.Ignore
            anchors { left: true; right: true; top: true; bottom: true }
            WlrLayershell.layer: WlrLayer.Overlay; WlrLayershell.namespace: "quickshell:umbra-record"
            mask: Region {}
            // one line and three fainter ones round it; each lies in its own ring of pixels, from 1 px outside the area
            Repeater {
                model: [{ o: 3, w: 2, a: 1 }, { o: 5, w: 2, a: 0.34 }, { o: 8, w: 3, a: 0.16 }, { o: 12, w: 4, a: 0.07 }]
                delegate: Rectangle {
                    required property var modelData
                    x: rim.b.x - modelData.o; y: rim.b.y - modelData.o; width: rim.b.width + 2 * modelData.o; height: rim.b.height + 2 * modelData.o
                    radius: modelData.o - 1; color: "transparent"; border.width: modelData.w; border.color: Qt.alpha(rim.held ? BarStyle.faint : BarStyle.accent, modelData.a)
                }
            }
        }
    }
}
