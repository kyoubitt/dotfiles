import Quickshell
import Umbra.Windows

// The plugin's list of the latest recordings. A file of its own: without the plugin only this one fails to load (ClipStrip).
ClipList { folder: BarTools.recordDir; maker: Quickshell.shellPath("scripts/clip.sh"); most: 20 }
