pragma Singleton

import Quickshell
import "fuzzysort.js" as Sort

// fuzzysort (its author and licence are in the file) as something QML can import
Singleton {
    function prepare(words: string): var { return Sort.prepare(words) }
    function go(search: string, things: var, options: var): var { return Sort.go(search, things, options) }
}
