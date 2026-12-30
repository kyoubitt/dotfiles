import QtQuick

// Undo, redo, reset and Done: the same four in the same order in both editors.
Row {
    id: root
    property bool canUndo: false
    property bool canRedo: false
    signal undo()
    signal redo()
    signal reset()
    signal done()
    spacing: 4
    PanelButton { tone: "plain"; size: 40; iconSize: 20; icon: "undo"; tip: "Undo"; enabled: root.canUndo; opacity: enabled ? 1 : 0.4; onTapped: root.undo() }
    PanelButton { tone: "plain"; size: 40; iconSize: 20; icon: "redo"; tip: "Redo"; enabled: root.canRedo; opacity: enabled ? 1 : 0.4; onTapped: root.redo() }
    BarButton { tone: "plain"; width: resetText.implicitWidth + 28; height: 40; radius: BarStyle.radiusMedium; onTapped: root.reset(); BarText { id: resetText; anchors.centerIn: parent; text: "Reset" } }
    BarButton { id: end; tone: "filled"; width: endText.implicitWidth + 36; height: 40; radius: BarStyle.radiusMedium; onTapped: root.done(); BarText { id: endText; anchors.centerIn: parent; text: "Done"; color: end.ink; font.weight: Font.Bold } }
}
