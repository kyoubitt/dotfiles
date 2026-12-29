import QtQuick
import qs
import qs.services
import qs.modules.common

// The tools of the right panel, as sections that fold open.
// Order and visibility can be set in `bars.sidebars.rightOrder` / `rightHidden`.
Column {
    id: root

    spacing: 10

    readonly property var defaults: ["timer", "calculator", "converter", "notes"]
    readonly property var stored: Config.options?.bars?.sidebars?.rightOrder ?? []
    readonly property var order: root.stored.filter(n => root.defaults.includes(n)).concat(root.defaults.filter(n => !root.stored.includes(n)))
    readonly property var hidden: Config.options?.bars?.sidebars?.rightHidden ?? []

    // ---- Sections
    Component {
        id: cTimer
        AccordionSection {
            width: root.width
            name: "timer"; icon: "timer"; title: "Timer and focus"
            summary: Focus.on ? "Focus, " + BarTools.clock(Focus.left) + " left" : (TimerService.countdownRunning ? "Running" : (TimerService.stopwatchRunning ? "Stopwatch running" : "Countdown, stopwatch, focus"))
            TimerSection { width: parent.width }
        }
    }
    Component {
        id: cCalculator
        AccordionSection {
            width: root.width
            name: "calculator"; icon: "calculate"; title: "Calculator"
            summary: "Keypad"
            CalculatorSection { width: parent.width }
        }
    }
    Component {
        id: cConverter
        AccordionSection {
            width: root.width
            name: "converter"; icon: "straighten"; title: "Converter"
            summary: "Length, mass, temperature, speed"
            ConverterSection { width: parent.width }
        }
    }
    Component {
        id: cNotes
        AccordionSection {
            width: root.width
            name: "notes"; icon: "edit_note"; title: "Notes"
            summary: "Scratch note"
            NotesSection { width: parent.width }
        }
    }
    readonly property var comps: ({
        timer: cTimer, calculator: cCalculator, converter: cConverter, notes: cNotes
    })

    SectionStack {
        width: parent.width
        names: root.defaults
        order: root.order
        hidden: root.hidden
        comps: root.comps
        onMoved: list => Config.options.bars.sidebars.rightOrder = list
    }
}
