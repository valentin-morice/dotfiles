// Quickshell entry point. For now this is only the Bluetooth and Wi-Fi menus,
// running alongside waybar; open them with
//
//   qs ipc call menu toggle bluetooth
//   qs ipc call menu toggle wifi
//
// Only one menu is open at a time; opening one closes the other.

import QtQuick
import Quickshell
import Quickshell.Io

ShellRoot {
    id: shell

    BluetoothMenu { id: bluetooth }
    WifiMenu { id: wifi }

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
}
