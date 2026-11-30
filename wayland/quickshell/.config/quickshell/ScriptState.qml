import QtQuick
import Quickshell
import Quickshell.Io

// State from one of the waybar-* scripts ({"text","tooltip","class"}), for
// places that need the state but not a bar item (the Control Centre tiles).
// Re-runs on demand (run()) and when bar-refresh sends its signal number.
Scope {
    id: root

    property string exec
    property int signalNo: 0
    property string text: ""
    property string tooltip: ""
    property string cls: ""

    function run() { if (!proc.running) proc.running = true; }

    Process {
        id: proc
        command: ["sh", "-c", root.exec]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(text.trim().split("\n").pop() || "{}");
                    root.text = d.text ?? "";
                    root.tooltip = d.tooltip ?? "";
                    root.cls = d.class ?? "";
                } catch (e) {}
            }
        }
    }

    Connections {
        target: BarState
        function onRefresh(n) { if (n === root.signalNo) root.run(); }
    }

    Component.onCompleted: run()
}
