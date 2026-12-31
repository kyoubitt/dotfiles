pragma Singleton

import Quickshell
import Quickshell.Io
import qs.modules.common

// The list of things to do: { content, done }, in a file of its own.
Singleton {
    id: root
    property var list: []
    FileView {
        id: file
        path: Directories.todoPath; printErrors: false
        onLoaded: { try { root.list = JSON.parse(text()) } catch (e) { console.warn("[To do] cannot be read:", e) } }
    }
    function keep(next: var): void { list = next; file.setText(JSON.stringify(next)) }
    function addTask(content: string): void { keep([...list, { content, done: false }]) }
    function mark(at: int, done: bool): void { keep(list.map((t, i) => i === at ? Object.assign({}, t, { done }) : t)) }
    function markDone(at: int): void { mark(at, true) }
    function markUnfinished(at: int): void { mark(at, false) }
    function deleteItem(at: int): void { keep(list.filter((t, i) => i !== at)) }
}
