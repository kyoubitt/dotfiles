import QtQuick
import Umbra.Windows

// The plugin's own word on whether it works here. A file of its own: without the plugin only this one fails to load.
QtObject {
    readonly property bool works: Windows.works
    function keep(ids: var): void { Windows.keep(ids) }
}
