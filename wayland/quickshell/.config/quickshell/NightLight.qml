pragma Singleton

// gammastep's night light on/off, for the Control Centre tile. "Off" is the
// flag file nightlight-toggle keeps ($XDG_RUNTIME_DIR/nightlight.off); it
// sends bar-refresh 10 after every flip, and gammastep.service's drop-in does
// on (re)start, so the file is re-read then. No script, no polling.

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property bool on: true

    function toggle() {
        Quickshell.execDetached([Quickshell.env("HOME") + "/.local/bin/nightlight-toggle"]);
    }

    FileView {
        id: flag
        path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/nightlight.off"
        printErrors: false
        onLoaded: root.on = false           // the flag exists (it's empty)
        onLoadFailed: root.on = true
    }

    Connections {
        target: BarState
        function onRefresh(n) { if (n === 10) flag.reload(); }
    }
}
