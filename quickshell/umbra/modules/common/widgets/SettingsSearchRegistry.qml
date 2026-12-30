pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.modules.common

Singleton {
    id: root

    // Lista de entradas de opciones de Settings
    // Cada entrada: { id, control, pageIndex, pageName, section, label, description, keywords }
    property var entries: []
    property int _nextId: 0
    
    // Lista de CollapsibleSection registradas para manejo de expand/collapse
    property var collapsibleSections: []
    
    
    
    // Verifica si control es descendiente de section
    function _isDescendantOf(control, section) {
        var p = control;
        while (p) {
            if (p === section) return true;
            p = p.parent;
        }
        return false;
    }
    

    // Genera keywords automáticos a partir del texto
    function _generateKeywords(label: string, section: string, description: string): list<string> {
        var text = (label + " " + section + " " + description).toLowerCase();
        var words = text.split(/[\s\-_:,\.]+/).filter(w => w.length > 2);
        var unique = [];
        for (var i = 0; i < words.length; i++) {
            if (unique.indexOf(words[i]) === -1)
                unique.push(words[i]);
        }
        return unique;
    }

    function registerOption(meta) {
        if (!meta || !meta.control)
            return -1;

        var pageIndex = meta.pageIndex !== undefined ? meta.pageIndex : -1;
        var pageName = meta.pageName || "";
        var section = meta.section || "";
        var label = meta.label || "";
        var description = meta.description || "";
        var providedKeywords = meta.keywords || [];
        
        var autoKeywords = _generateKeywords(label, section, description);
        var allKeywords = providedKeywords.concat(autoKeywords);

        var id = _nextId++;
        var entry = {
            id: id,
            control: meta.control,
            pageIndex: pageIndex,
            pageName: pageName,
            section: section,
            label: label,
            description: description,
            keywords: allKeywords
        };

        entries = entries.concat([entry]);
        return id;
    }

    function unregisterControl(control) {
        if (!control)
            return;
        var newEntries = [];
        for (var i = 0; i < entries.length; ++i) {
            if (entries[i].control !== control)
                newEntries.push(entries[i]);
        }
        entries = newEntries;
    }

    function clear() {
        entries = [];
        _nextId = 0;
    }

    
}
