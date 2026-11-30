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

Singleton {
    readonly property bool isHyprland: Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") !== null
    readonly property bool isSway: !isHyprland && Quickshell.env("SWAYSOCK") !== null

    // Name of the output holding keyboard focus ("eDP-1", "DP-3", …).
    readonly property string focusedOutput: isHyprland ? (Hyprland.focusedMonitor?.name ?? "")
                                          : isSway ? (I3.focusedMonitor?.name ?? "")
                                          : ""

    // The ShellScreen for that output, falling back to the first screen.
    readonly property ShellScreen focusedScreen:
        Quickshell.screens.find(s => s.name === focusedOutput) ?? Quickshell.screens[0] ?? null
}
