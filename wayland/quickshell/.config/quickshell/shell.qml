// Quickshell entry point, running alongside waybar: the Bluetooth and Wi-Fi
// menus and the volume / brightness / mic overlay.
//
//   qs ipc call menu toggle bluetooth|wifi     (waybar clicks)
//   qs ipc call osd volume <0-100> <muted>     (~/.local/bin/volume-notify)
//   qs ipc call osd brightness <0-100>         (~/.local/bin/brightness-notify)
//   qs ipc call osd mic <muted>                (~/.local/bin/toggle-mic-mute)
//
// Only one menu is open at a time; opening one closes the other. The Wi-Fi
// password dialog is its own window (PasswordDialog.qml), opened by the menu.

import QtQuick
import Quickshell
import Quickshell.Io

ShellRoot {
    id: shell

    BluetoothMenu { id: bluetooth }
    WifiMenu { id: wifi; passwordDialog: wifiPassword }
    PasswordDialog { id: wifiPassword }
    Osd { id: osd }

    readonly property var menus: ({ bluetooth: bluetooth, wifi: wifi })

    IpcHandler {
        target: "menu"

        function toggle(name: string): void {
            const m = shell.menus[name];
            if (!m) { console.warn(`menu: unknown "${name}"`); return; }
            const willOpen = !m.open;
            for (const k in shell.menus) shell.menus[k].open = false;
            m.open = willOpen;
        }

        function close(): void {
            for (const k in shell.menus) shell.menus[k].open = false;
        }
    }

    IpcHandler {
        target: "osd"

        function volume(level: int, muted: bool): void { osd.show("volume", level, muted) }
        function brightness(level: int): void { osd.show("brightness", level, false) }
        function mic(muted: bool): void { osd.show("mic", 0, muted) }
    }
}
