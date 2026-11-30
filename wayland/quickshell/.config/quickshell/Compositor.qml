pragma Singleton

// The ONE place that knows which compositor we're under. Everything else asks
// this file, so moving between sway and Hyprland means editing only here.
//
// Only the branch for the running compositor is ever evaluated, so the other
// module's singleton never instantiates (and never tries to open a socket that
// isn't there).

import QtQuick
import Quickshell
import Quickshell.I3
import Quickshell.Hyprland
import Quickshell.Io

Singleton {
    id: root

    readonly property bool isHyprland: Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") !== null
    readonly property bool isSway: !isHyprland && Quickshell.env("SWAYSOCK") !== null

    // Name of the output holding keyboard focus ("eDP-1", "DP-3", …).
    readonly property string focusedOutput: isHyprland ? (Hyprland.focusedMonitor?.name ?? "")
                                          : isSway ? (I3.focusedMonitor?.name ?? "")
                                          : ""

    // The ShellScreen for that output, falling back to the first screen.
    readonly property ShellScreen focusedScreen:
        Quickshell.screens.find(s => s.name === focusedOutput) ?? Quickshell.screens[0] ?? null

    // Is a fullscreen window showing on the focused output? The bar is hidden
    // behind it then, so overlays move up to the screen edge (topInset) instead
    // of leaving a bar-sized gap over the video — what dunst-fullscreen-offset
    // used to do for dunst.
    readonly property bool fullscreen: isHyprland
        ? (Hyprland.focusedMonitor?.activeWorkspace?.hasFullscreen ?? false)
        : swayFullscreenOutputs.includes(focusedOutput)

    // Where cards start below the top edge: 32px bar + 8px gap, or 8px over
    // fullscreen. Menus, OSD and toasts all use this.
    readonly property int topInset: fullscreen ? 8 : 40

    // Workspaces on one output, oldest number first, normalised across
    // compositors: { name, focused, visible (shown on its output), urgent, ws }.
    // Bindings that call this re-evaluate when any of those change.
    function workspacesOn(output) {
        if (isHyprland)
            return Hyprland.workspaces.values
                .filter(w => w.monitor?.name === output && w.id > 0)
                .sort((a, b) => a.id - b.id)
                .map(w => ({ name: w.name, focused: Hyprland.focusedWorkspace === w,
                             visible: w.monitor?.activeWorkspace === w,
                             urgent: w.urgent ?? false, ws: w }));
        if (isSway)
            return I3.workspaces.values
                .filter(w => w.monitor?.name === output)
                .sort((a, b) => a.number - b.number)
                .map(w => ({ name: w.name, focused: w.focused, visible: w.active,
                             urgent: w.urgent, ws: w }));
        return [];
    }

    function activateWorkspace(entry) { entry.ws.activate(); }

    // sway binding mode ("resize" …); "" in the default mode.
    property string mode: ""

    // --- sway: fullscreen per output, from the tree --------------------------
    // sway's IPC has no "fullscreen" property, so re-read the tree when a
    // window goes (un)fullscreen, opens, closes or moves, or the workspace
    // changes. Focus/title events are ignored: they don't change the answer,
    // and terminal title updates would make this run constantly.
    property var swayFullscreenOutputs: []

    I3IpcListener {
        subscriptions: root.isSway ? ["window", "workspace", "mode"] : []
        onIpcEvent: event => {
            if (event.type === "mode") {
                let change = "default";
                try { change = JSON.parse(event.data).change; } catch (e) {}
                root.mode = change === "default" ? "" : change;
                return;
            }
            if (event.type === "window") {
                let change = "";
                try { change = JSON.parse(event.data).change; } catch (e) {}
                if (!["fullscreen_mode", "close", "new", "move", "floating"].includes(change)) return;
            }
            treeDebounce.restart();
        }
    }

    Timer {
        id: treeDebounce
        interval: 60
        onTriggered: if (!tree.running) tree.running = true
    }

    Process {
        id: tree
        command: ["swaymsg", "-t", "get_tree"]
        stdout: StdioCollector {
            onStreamFinished: {
                let found = [];
                try {
                    const walk = (node, output) => {
                        if (node.type === "output") output = node.name;
                        if (node.fullscreen_mode === 1 && node.visible && output
                            && !found.includes(output)) found.push(output);
                        for (const c of node.nodes ?? []) walk(c, output);
                        for (const c of node.floating_nodes ?? []) walk(c, output);
                    };
                    walk(JSON.parse(text), "");
                } catch (e) {
                    console.warn("Compositor: couldn't parse sway tree:", e);
                }
                root.swayFullscreenOutputs = found;
            }
        }
    }

    Component.onCompleted: if (isSway) tree.running = true
}
