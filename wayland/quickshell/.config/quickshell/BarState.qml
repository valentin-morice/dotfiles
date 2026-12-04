pragma Singleton

// On/off switch between the Quickshell bar and waybar, so the new bar can be
// tried and backed out of instantly (`qs ipc call bar enable|disable|toggle`).
//
// State lives in ~/.local/state/quickshell-bar ("1" = Quickshell bar). waybar's
// launch.sh and waybar.service read the same file and stay down while it's 1,
// so a sway reload or login can't bring back a second bar. If Quickshell fails
// for good, quickshell-failed.service writes 0 and starts waybar.

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property string path:
        (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/quickshell-bar"

    property bool enabled: false

    // Idle inhibitor toggle (the Control Centre's ☕ button; the bar shows it
    // while on). Session-only, like waybar's.
    property bool inhibitIdle: false

    // Script modules get refreshed by number, like waybar's RTMIN+N signals
    // (sent by ~/.local/bin/bar-refresh).
    signal refresh(int n)

    function setEnabled(on) {
        enabled = on;
        file.setText(on ? "1\n" : "0\n");
        Quickshell.execDetached(["systemctl", "--user", on ? "stop" : "start", "waybar.service"]);
    }

    FileView {
        id: file
        path: root.path
        printErrors: false
        onLoaded: {
            root.enabled = text().trim() === "1";
            // Logged in with the Quickshell bar on: make sure waybar is down.
            if (root.enabled)
                Quickshell.execDetached(["systemctl", "--user", "stop", "waybar.service"]);
        }
        onLoadFailed: root.enabled = false
    }
}
