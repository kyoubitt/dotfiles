import QtQuick
import qs
import qs.services
import qs.modules.common
import qs.modules.desktopWidgets

// The tools of the right panel, as sections that fold open.
// Order and visibility can be set in `bars.sidebars.rightOrder` / `rightHidden`.
Column {
    id: root

    spacing: 10
    property bool watching: visible
    property var screenRef: null

    readonly property var defaults: ["timer", "calculator", "converter", "notes"]
    readonly property var stored: Config.options?.bars?.sidebars?.rightOrder ?? []
    // the pinned widgets first, until they are moved
    readonly property var cards: WidgetPlaces.pinned.map(n => "w:" + n)
    readonly property var all: cards.concat(defaults)
    readonly property var order: root.cards.filter(n => !root.stored.includes(n)).concat(root.stored.filter(n => root.all.includes(n)), root.defaults.filter(n => !root.stored.includes(n)))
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
    // a desktop widget, alive while the panel is open, as wide as the panel lets it
    Component {
        id: cCard
        AccordionSection {
            id: sec
            readonly property string card: String(parent?.name ?? "").slice(2)
            readonly property var about: WidgetRegistry.of(card)
            width: root.width
            name: "w:" + card; icon: about.icon; title: about.title
            Item {
                width: parent.width; implicitHeight: view.height * view.scale
                CardView {
                    id: view
                    name: sec.card; screenRef: root.screenRef; bare: true
                    active: root.watching && sec.expanded && sec.card !== ""
                    readonly property var known: WidgetRegistry.of(sec.card)
                    width: item ? item.width : known.w; height: item ? item.height : known.h
                    scale: Math.min(1, parent.width / Math.max(1, width))
                    transformOrigin: Item.TopLeft
                    x: Math.round((parent.width - width * scale) / 2)
                }
            }
        }
    }
    readonly property var comps: Object.assign(root.cards.reduce((o, n) => { o[n] = cCard; return o }, {}), {
        timer: cTimer, calculator: cCalculator, converter: cConverter, notes: cNotes
    })

    SectionStack {
        width: parent.width
        names: root.all
        order: root.order
        hidden: root.hidden
        comps: root.comps
        onMoved: list => Config.options.bars.sidebars.rightOrder = list
    }
}
