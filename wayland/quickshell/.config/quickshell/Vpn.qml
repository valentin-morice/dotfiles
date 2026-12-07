pragma Singleton

// Proton VPN state, for the bar item, the Control Centre tile and VpnMenu.
//
// waybar-vpn still does the reading (NetworkManager, plus vpn-toggle's
// in-flight file; it documents both), so waybar keeps working as the fallback
// bar. What changed is when it runs: on every NetworkManager event (one
// long-running `nmcli monitor`, debounced), on bar-refresh 12 (vpn-toggle
// before and after a switch, vpn-portforward when the port changes), and on
// refresh(). No polling.

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property string icon: ""        // Material glyph; "" = proton-vpn-cli not installed
    property string cls: ""         // connected · busy · blocked · disconnected
    property string status: ""      // "FR#505 · port 51234", "Off", "Connecting…"
    property string server: ""      // "FR#505" while connected
    property string port: ""        // forwarded port, once vpn-portforward has one

    readonly property bool available: icon !== ""
    readonly property bool connected: cls === "connected"
    readonly property bool busy: cls === "busy"
    readonly property bool blocked: cls === "blocked"

    readonly property string bin: Quickshell.env("HOME") + "/.local/bin/"

    function refresh() {
        if (reader.running) again = true;
        else reader.running = true;
    }
    property bool again: false      // a refresh arrived mid-read: read once more

    // vpn-toggle detaches and does the locking, toasts and pending state.
    function toggle() { Quickshell.execDetached([bin + "vpn-toggle"]); }
    function connect(country) {
        Quickshell.execDetached([bin + "vpn-toggle", "connect",
            ...(country ? ["--country", country] : []), "--p2p"]);
    }
    function disconnect() { Quickshell.execDetached([bin + "vpn-toggle", "disconnect"]); }

    Process {
        id: reader
        command: [root.bin + "waybar-vpn"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(text.trim().split("\n").pop() || "{}");
                    root.icon = d.text ?? "";
                    root.cls = d.class ?? "";
                    root.status = d.status ?? "";
                    root.server = d.server ?? "";
                    root.port = d.port ?? "";
                } catch (e) {
                    console.warn("vpn: waybar-vpn: not JSON:", text);
                }
            }
        }
        onExited: if (root.again) { root.again = false; Qt.callLater(root.refresh); }
    }

    // Any NetworkManager change (a connection (de)activating, the kill-switch
    // dummy appearing…) prints lines here; a burst becomes one read.
    Process {
        id: monitor
        running: true
        command: ["nmcli", "monitor"]
        stdout: SplitParser { onRead: debounce.restart() }
        // NetworkManager restarting ends the monitor: start it again shortly.
        onExited: respawn.restart()
    }
    Timer { id: debounce; interval: 250; onTriggered: root.refresh() }
    Timer { id: respawn; interval: 5000; onTriggered: { monitor.running = true; root.refresh(); } }

    Connections {
        target: BarState
        function onRefresh(n) { if (n === 12) root.refresh(); }
    }

    Component.onCompleted: refresh()
}
