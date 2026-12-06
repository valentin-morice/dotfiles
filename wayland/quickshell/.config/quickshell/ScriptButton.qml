import QtQuick
import Quickshell
import Quickshell.Io

// A bar item fed by one of the existing waybar custom-module scripts, unchanged:
// it prints waybar JSON ({"text","tooltip","class"}); empty text hides the item.
// Refreshed on `interval` and/or when bar-refresh sends its `signalNo` (the old
// RTMIN+N number). The text is a Material Symbols glyph, drawn by BarButton.
//
// Class → look, replacing waybar's style.css rules:
//   recording, blocked   red (screen / meeting recording; VPN kill switch
//                        up with no tunnel)
//   stale                dimmed (mail daemon not running)
//   busy, processing     pulsing (VPN connecting, notes being written)
BarButton {
    id: root

    property string exec
    property int interval: 0            // ms; 0 = only on start + signal
    property int signalNo: 0
    property string onClick: ""
    property string onRightClick: ""
    property bool scriptTooltip: true   // false: ignore the script's tooltip (item has a menu instead)

    property string cls: ""

    visible: icon !== ""
    color: cls === "recording" || cls === "blocked" ? Theme.urgent : Theme.fg
    dim: cls === "stale"
    pulse: cls === "busy" || cls === "processing"

    function run() { if (!proc.running) proc.running = true; }

    onClicked: if (onClick) Quickshell.execDetached(["sh", "-c", onClick])
    onRightClicked: if (onRightClick) Quickshell.execDetached(["sh", "-c", onRightClick])

    Process {
        id: proc
        command: ["sh", "-c", root.exec]
        stdout: StdioCollector {
            onStreamFinished: {
                const line = text.trim().split("\n").pop() ?? "";
                try {
                    const d = JSON.parse(line || "{}");
                    root.icon = d.text ?? "";
                    root.tooltip = root.scriptTooltip ? (d.tooltip ?? "") : "";
                    root.cls = d.class ?? "";
                } catch (e) {
                    console.warn(`bar: ${root.exec}: not JSON:`, line);
                }
            }
        }
    }

    Timer {
        running: root.interval > 0 && BarState.enabled
        interval: Math.max(1000, root.interval)
        repeat: true
        onTriggered: root.run()
    }

    Connections {
        target: BarState
        function onRefresh(n) { if (n === root.signalNo) root.run(); }
        function onEnabledChanged() { if (BarState.enabled) root.run(); }
    }

    Component.onCompleted: run()
}
